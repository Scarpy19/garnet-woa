#!/usr/bin/env python3
# Bluetooth PAN NAP on this PC for the garnet Windows link.
# Creates a configured bridge and DHCP via dnsmasq, registers
# BlueZ NetworkServer1 "nap". No NAT/internet forwarding. Ctrl+C cleans up.
# Needs ufw rule: sudo ufw allow in on br-bt (DHCP/SSH on the BT bridge only).
# Usage: sudo python3 -I tools/pc/bt_nap.py
# Opt-in PC-initiated reconnect (NAP dials the phone's PANU, PSM 15):
#   sudo python3 -I tools/pc/bt_nap.py --dial "$GARNET_BT_MAC" [--dial-minutes 30]
# While no BNEP session to MAC exists, tries every 10 s; gives up after N
# minutes of continuous no-link (0 = forever; re-armed when a link comes up again).
import argparse, ctypes, fcntl, os, signal, socket, struct, subprocess, sys, threading, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.pc.localenv import get
import dbus
from gi.repository import GLib
from dbus.mainloop.glib import DBusGMainLoop

BR, ADAPTER = "br-bt", "/org/bluez/hci0"

# Linux Bluetooth constants (include/net/bluetooth, include/uapi/linux)
BTPROTO_L2CAP, BTPROTO_BNEP = 0, 4
SOL_BLUETOOTH, BT_SECURITY, BT_SECURITY_MEDIUM = 274, 4, 2
SOL_L2CAP, L2CAP_OPTIONS = 6, 1
BNEP_PSM, BNEP_MTU = 15, 1691
SVC_PANU, SVC_NAP = 0x1115, 0x1116
BNEPCONNADD = 0x400442C8      # _IOW('B', 200, int)
BNEPGETCONNLIST = 0x800442D2  # _IOR('B', 210, int)
SIOCBRADDIF = 0x89A2
SETUP_RSP = {0: "success", 1: "invalid dst UUID", 2: "invalid src UUID",
             3: "invalid UUID size", 4: "connection not allowed"}

def log(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)

def sh(*a, check=True):
    try:
        return subprocess.run(a, check=check)
    except FileNotFoundError:
        if check:
            raise
        print("skip (not installed):", a[0], flush=True)

def bnep_conns():
    """Kernel BNEP sessions as (peer MAC upper, conninfo device name) pairs."""
    n = 16
    ci = ctypes.create_string_buffer(32 * n)  # struct bnep_conninfo = 32 B
    req = bytearray(struct.pack("=I4xQ", n, ctypes.addressof(ci)))
    with socket.socket(socket.AF_BLUETOOTH, socket.SOCK_RAW, BTPROTO_BNEP) as s:
        fcntl.ioctl(s.fileno(), BNEPGETCONNLIST, req)
    cnum = struct.unpack_from("=I", req)[0]
    out = []
    for i in range(min(cnum, n)):
        raw = ci.raw[32 * i:32 * i + 32]
        mac = ":".join("%02X" % b for b in raw[8:14])          # dst[6]
        name = raw[14:30].split(b"\0")[0].decode(errors="replace")  # device[16]
        out.append((mac, name))
    return out

def bnep_peers():
    """Set of peer MACs (upper-case) with a kernel BNEP session (incoming or dialed)."""
    out = set()
    for mac, _ in bnep_conns():
        out.add(mac)
        out.add(":".join(reversed(mac.split(":"))))  # order-agnostic
    return out

def ifattr(name, attr):
    try:
        with open(f"/sys/class/net/{name}/{attr}") as f:
            return f.read().strip()
    except OSError:
        return ""

def is_bt_port(name):
    """True for a Bluetooth (BNEP) netdev, including udev-renamed enx*."""
    return ("DEVTYPE=bluetooth" in ifattr(name, "uevent") or
            os.path.realpath(f"/sys/class/net/{name}/device/subsystem").endswith("/bluetooth"))

def resolve_bnep(name, skip=()):
    """Resolve conninfo device name (bnepN or udev-renamed) to the live ifname."""
    try:
        cur = socket.if_indextoname(socket.if_nametoindex(name))  # survives rename
        if is_bt_port(cur) or cur.startswith("bnep"):
            return cur
    except OSError:
        pass
    cands = [n for n in os.listdir("/sys/class/net") if n not in skip and is_bt_port(n)]
    return cands[0] if cands else None

def ensure_bnep_ports():
    """Enslave every surviving kernel BNEP interface to br-bt and bring it UP."""
    try:
        conns = bnep_conns()
    except OSError as e:
        log("bnep: BNEPGETCONNLIST failed:", e)
        return
    used = set()
    for _, name in conns:
        if not name:
            continue
        cur = resolve_bnep(name, used)
        if not cur:
            log(f"bnep: no interface for {name}")
            continue
        used.add(cur)
        master = os.path.basename(os.path.realpath(f"/sys/class/net/{cur}/master"))
        flags = ifattr(cur, "flags")
        up = bool(int(flags, 16) & 1) if flags.startswith("0x") else False
        if master == BR and up:
            continue
        fixed = False
        if master != BR:
            try:
                idx = socket.if_nametoindex(cur)
                with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as u:
                    fcntl.ioctl(u.fileno(), SIOCBRADDIF, struct.pack("=16si20x", BR.encode(), idx))
                fixed = True
            except OSError as e:
                log(f"bnep: enslave {cur} to {BR} failed:", e)
                continue
        if not up:
            sh("ip", "link", "set", "dev", cur, "up", check=False)
            fixed = True
        if fixed:
            log(f"reattach {cur} to {BR}")

def dial_once(mac):
    """L2CAP PSM 15 -> BNEP SETUP(dst=PANU, src=NAP) -> BNEPCONNADD -> br-bt."""
    s = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_SEQPACKET, BTPROTO_L2CAP)
    try:
        s.setsockopt(SOL_BLUETOOTH, BT_SECURITY, struct.pack("BB", BT_SECURITY_MEDIUM, 0))
        o = bytearray(s.getsockopt(SOL_L2CAP, L2CAP_OPTIONS, 12))
        struct.pack_into("=HH", o, 0, BNEP_MTU, BNEP_MTU)  # omtu, imtu
        s.setsockopt(SOL_L2CAP, L2CAP_OPTIONS, bytes(o))
        s.settimeout(20)
        s.connect((mac, BNEP_PSM))
        s.send(struct.pack(">BBBHH", 0x01, 0x01, 2, SVC_PANU, SVC_NAP))
        s.settimeout(10)
        for _ in range(5):
            pkt = s.recv(BNEP_MTU)
            log("dial rx", pkt[:16].hex())
            if len(pkt) >= 4 and (pkt[0] & 0x7F) == 0x01 and pkt[1] == 0x02:
                code = struct.unpack_from(">H", pkt, 2)[0]
                break
        else:
            raise RuntimeError("no SETUP_CONNECTION_RSP")
        log(f"dial SETUP_RSP 0x{code:04x} ({SETUP_RSP.get(code, '?')})")
        if code:
            return False
        req = bytearray(struct.pack("=iIH16s2x", s.fileno(), 0, SVC_NAP, b"bnep%d"))
        with socket.socket(socket.AF_BLUETOOTH, socket.SOCK_RAW, BTPROTO_BNEP) as c:
            fcntl.ioctl(c.fileno(), BNEPCONNADD, req)  # kernel keeps its own sock ref
        name = req[10:26].split(b"\0")[0].decode()
        idx = socket.if_nametoindex(name)  # index survives udev rename
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as u:
            fcntl.ioctl(u.fileno(), SIOCBRADDIF, struct.pack("=16si20x", BR.encode(), idx))
        time.sleep(1.5)  # let udev rename (enx<mac>) settle before up
        cur = socket.if_indextoname(idx)
        sh("ip", "link", "set", "dev", cur, "up", check=False)
        log(f"dial OK: {name} -> {cur} (ifindex {idx}) on {BR}")
        return True
    finally:
        s.close()

def dialer(mac, minutes, stop):
    mac = mac.upper()
    down_since, gave_up, was_up = None, False, None
    while not stop.is_set():
        try:
            up = mac in bnep_peers()
        except OSError as e:
            log("dial: BNEPGETCONNLIST failed:", e); up = False
        if up != was_up:
            log("dial: link", "UP" if up else "DOWN", mac)
            was_up = up
        if up:
            down_since, gave_up = None, False
            ensure_bnep_ports()
        else:
            down_since = down_since or time.monotonic()
            if minutes and time.monotonic() - down_since > minutes * 60:
                if not gave_up:
                    log(f"dial: giving up after {minutes} min; waiting for incoming link")
                    gave_up = True
            else:
                try:
                    dial_once(mac)
                except Exception as e:
                    log("dial attempt failed:", type(e).__name__, e)
        stop.wait(10)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dial", metavar="MAC", nargs="?", const="",
                    help="opt-in: PC dials phone PANU when no link")
    ap.add_argument("--dial-minutes", type=float, default=30,
                    help="give up after N min without a link; 0 = keep dialing forever")
    args = ap.parse_args()
    bridge_cidr = get("BT_BRIDGE_CIDR")
    dhcp_start, dhcp_end = get("BT_DHCP_START"), get("BT_DHCP_END")
    dongle_mac, win_bt_ip = get("BT_DONGLE_MAC"), get("WIN_BT_IP")
    if not all((bridge_cidr, dhcp_start, dhcp_end)):
        sys.exit("BT_BRIDGE_CIDR, BT_DHCP_START, and BT_DHCP_END are required in tools/local.env")
    if args.dial == "":
        args.dial = get("GARNET_BT_MAC")
        if not args.dial:
            sys.exit("GARNET_BT_MAC is required for --dial")
    if os.geteuid() != 0:
        sys.exit("run with sudo")
    sh("rfkill", "unblock", "bluetooth", check=False)
    sh("bluetoothctl", "power", "on")
    sh("ip", "link", "add", BR, "type", "bridge", check=False)
    sh("ip", "addr", "replace", bridge_cidr, "dev", BR)
    sh("ip", "link", "set", BR, "up")
    ensure_bnep_ports()  # re-enslave BNEP sessions that survived a bt_nap restart
    dns_args = ["dnsmasq", "--keep-in-foreground", "--bind-interfaces",
        "--interface=" + BR, "--except-interface=lo", "--port=0",
        "--dhcp-range=" + dhcp_start + "," + dhcp_end + ",12h",
        "--dhcp-option=3", "--dhcp-option=6",
        "--pid-file=/run/garnet-bt-dnsmasq.pid", "--log-dhcp"]
    if dongle_mac and win_bt_ip:
        dns_args.append("--dhcp-host=" + dongle_mac + "," + win_bt_ip)
    dns = subprocess.Popen(dns_args)
    DBusGMainLoop(set_as_default=True)
    bus = dbus.SystemBus()
    ns = dbus.Interface(bus.get_object("org.bluez", ADAPTER), "org.bluez.NetworkServer1")
    ns.Register("nap", BR)
    print(f"NAP up on {BR} {bridge_cidr}; DHCP configured. Ctrl+C to stop.", flush=True)
    stop_ev = threading.Event()
    if not args.dial:
        def watchdog():
            while not stop_ev.wait(10):
                ensure_bnep_ports()  # fixes incoming sessions without --dial
        threading.Thread(target=watchdog, daemon=True).start()
    if args.dial:
        budget = "forever" if not args.dial_minutes else f"{args.dial_minutes} min"
        log(f"dial mode: {args.dial} every 10 s, budget {budget}")
        threading.Thread(target=dialer, args=(args.dial, args.dial_minutes, stop_ev),
                         daemon=True).start()
    loop = GLib.MainLoop()
    def stop(*_):
        stop_ev.set(); loop.quit()
    signal.signal(signal.SIGINT, stop); signal.signal(signal.SIGTERM, stop)
    try:
        loop.run()
    finally:
        stop_ev.set()
        try: ns.Unregister("nap")
        except Exception: pass
        dns.terminate()
        sh("ip", "link", "del", BR, check=False)
        print("NAP stopped", flush=True)

if __name__ == "__main__":
    main()
