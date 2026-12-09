#!/usr/bin/env python3
"""Provision Wi-Fi/BT MACs from the phone's Android copy to the Windows USB install.

Run as: python3 -I tools/pc/provision_macs.py MODE [options]

  --from-android   Read /data/vendor/mac_addr/{wlan,bt}.mac over adb (read-only,
                   no push, commands sent on stdin to `su -c sh`). Validate and
                   write private 0600 files in a 0700 outdir (default
                   collect/2026-12-08-macs/). Refuses to overwrite differing
                   existing files unless --force.
  --to-windows     Send the Wi-Fi MAC to the Windows install over SSH (host
                   `garnet`) and place it at
                   C:\\Windows\\System32\\drivers\\macaddress.txt (qcwlan
                   MacLocation override). --format colon (default, ASCII
                   XX:XX:XX:XX:XX:XX, no newline) or hex12 (XXXXXXXXXXXX).
                   --networkaddress instead runs tools/win/set_wifi_mac.ps1
                   (registry NetworkAddress fallback).

Reports masked values only (all octets hidden except the last). Never commits
or prints full MACs. Stdlib only.
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
DEFAULT_OUT = REPO / "collect" / "2026-12-08-macs"
IGNORED_SERIALS = {"BETW7HUKAQHIBYYL"}  # AGENTS.md: never use this adb device
WIN_MACFILE = r"C:\Windows\System32\drivers\macaddress.txt"
WIN_TMP = "macaddress.tmp"
SET_PS1 = REPO / "tools" / "win" / "set_wifi_mac.ps1"
SSH_HOST = "garnet"
HEX_RE = re.compile(r"^[0-9a-fA-F]{2}$")


def mask(mac_bytes_or_str) -> str:
    if isinstance(mac_bytes_or_str, (bytes, bytearray)):
        last = mac_bytes_or_str[-1]
    else:
        last = int(mac_bytes_or_str.split(":")[-1], 16)
    return f"XX:XX:XX:XX:XX:{last:02X}"


def fail(msg: str):
    sys.exit(f"ERROR: {msg}")


def validate(mac: bytes, what: str, allow_local: bool):
    if len(mac) != 6:
        fail(f"{what}: expected 6 bytes, got {len(mac)}")
    if mac == b"\x00" * 6 or mac == b"\xff" * 6:
        fail(f"{what}: all-zero or broadcast")
    if mac[0] & 1:
        fail(f"{what}: multicast bit set")
    if (mac[0] & 2) and not allow_local:
        fail(f"{what}: locally administered (random fallback?); use --allow-local to override")


def fmt_colon(mac: bytes) -> str:
    return ":".join(f"{b:02X}" for b in mac)


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=120, **kw)


def pick_serial(explicit):
    if explicit:
        return explicit
    out = run(["adb", "devices"]).stdout.splitlines()[1:]
    devs = [l.split()[0] for l in out if l.strip() and l.split()[1:2] == ["device"]]
    devs = [d for d in devs if d not in IGNORED_SERIALS]
    if len(devs) != 1:
        fail(f"need exactly one adb device (excluding ignored), found {len(devs)}")
    return devs[0]


READ_SCRIPT = """\
echo BEGIN_WLAN
od -An -tx1 -v /data/vendor/mac_addr/wlan.mac
echo SIZE_WLAN $(wc -c < /data/vendor/mac_addr/wlan.mac)
echo END_WLAN
echo BEGIN_BT
od -An -tx1 -v /data/vendor/mac_addr/bt.mac
echo SIZE_BT $(wc -c < /data/vendor/mac_addr/bt.mac)
echo END_BT
echo BEGIN_WLAN0
cat /sys/class/net/wlan0/address 2>/dev/null
echo END_WLAN0
exit
"""


def section(text: str, name: str) -> list[str]:
    m = re.search(rf"BEGIN_{name}\n(.*?)END_{name}", text, re.S)
    if not m:
        fail(f"missing section {name} in adb output (su denied?)")
    return m.group(1).splitlines()


def parse_od(lines: list[str], name: str) -> bytes:
    toks = []
    for l in lines:
        if l.startswith("SIZE_"):
            continue
        toks += l.split()
    if not all(HEX_RE.match(t) for t in toks):
        fail(f"{name}: non-hex output")
    return bytes(int(t, 16) for t in toks)


def write_private(path: Path, data: bytes, force: bool):
    if path.exists():
        old = path.read_bytes()
        if old == data:
            os.chmod(path, 0o600)
            return "unchanged"
        if not force:
            fail(f"{path.name} exists and differs; re-run with --force to replace")
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "wb") as f:
        f.write(data)
    os.chmod(path, 0o600)
    return "written"


def ensure_private_dir(d: Path):
    d.mkdir(parents=True, exist_ok=True)
    os.chmod(d, 0o700)


def mode_from_android(args):
    serial = pick_serial(args.serial)
    out = run(["adb", "-s", serial, "shell", "-T", "su -c sh"], input=READ_SCRIPT)
    if out.returncode != 0:
        fail(f"adb shell failed rc={out.returncode}")
    text = out.stdout
    wlan = parse_od(section(text, "WLAN"), "wlan.mac")
    bt = parse_od(section(text, "BT"), "bt.mac")
    for name, blob in (("WLAN", "wlan"), ("BT", "bt")):
        m = re.search(rf"SIZE_{name} (\d+)", text)
        if not m or int(m.group(1)) != 6:
            fail(f"{blob}.mac size is not 6 bytes")
    validate(wlan, "wlan.mac", args.allow_local)
    validate(bt, "bt.mac", args.allow_local)

    wl0 = [l.strip() for l in section(text, "WLAN0") if l.strip()]
    if wl0 and wl0[0].upper() != fmt_colon(wlan):
        print("WARN: Android wlan0 address differs from wlan.mac (expected if Android randomizes)")

    outdir = Path(args.outdir)
    ensure_private_dir(outdir)
    ref = outdir / "wifi_mac.txt"
    verify = "n/a (no reference)"
    if ref.exists():
        verify = "MATCH" if ref.read_bytes() == (fmt_colon(wlan) + "\n").encode() else "MISMATCH"
    r1 = write_private(ref, (fmt_colon(wlan) + "\n").encode(), args.force)
    r2 = write_private(outdir / "bt_mac.txt", (fmt_colon(bt) + "\n").encode(), args.force)
    print(f"serial: {serial}")
    print(f"wifi: {mask(wlan)} ({r1}) bt: {mask(bt)} ({r2}) -> {outdir}")
    print(f"verify wifi vs previous file: {verify}")


def load_wifi(outdir: Path) -> bytes:
    p = outdir / "wifi_mac.txt"
    if not p.exists():
        fail(f"{p} missing; run --from-android first")
    if (p.stat().st_mode & 0o077):
        fail(f"{p} is not 0600")
    m = re.search(r"((?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2})", p.read_text())
    if not m:
        fail("no MAC in wifi_mac.txt")
    mac = bytes(int(x, 16) for x in m.group(1).split(":"))
    validate(mac, "wifi_mac.txt", False)
    return mac


def ssh_ps(script: str):
    r = subprocess.run(["ssh", SSH_HOST, "powershell", "-NoProfile", "-Command", "-"],
                       input=script, capture_output=True, text=True, timeout=180)
    if r.returncode != 0:
        fail(f"remote powershell rc={r.returncode}: {r.stderr.strip()[:300]}")
    return r.stdout.strip()


def mode_to_windows(args):
    mac = load_wifi(Path(args.outdir))
    print(f"wifi: {mask(mac)}")
    if args.networkaddress:
        run_networkaddress(mac, Path(args.outdir))
        return
    text = fmt_colon(mac) if args.format == "colon" else fmt_colon(mac).replace(":", "")
    with tempfile.TemporaryDirectory(dir=args.outdir) as td:
        os.chmod(td, 0o700)
        local = Path(td) / "macaddress.txt"
        fd = os.open(local, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "wb") as f:
            f.write(text.encode("ascii"))  # no trailing newline
        r = run(["scp", "-q", "--", str(local), f"{SSH_HOST}:{WIN_TMP}"])
        if r.returncode != 0:
            fail(f"scp failed rc={r.returncode}")
    script = f"""$ErrorActionPreference='Stop'
$src = Join-Path $HOME '{WIN_TMP}'
Copy-Item -LiteralPath $src -Destination '{WIN_MACFILE}' -Force
$a = [IO.File]::ReadAllBytes($src); $b = [IO.File]::ReadAllBytes('{WIN_MACFILE}')
if (-not [Linq.Enumerable]::SequenceEqual([byte[]]$a, [byte[]]$b)) {{ throw 'copy mismatch' }}
Remove-Item -LiteralPath $src -Force
'OK ' + $b.Length + ' bytes, format={args.format}'
"""
    print(ssh_ps(script))
    print("NOTE: qcwlan reads this at driver load; reboot Windows, then check adapter MAC.")


def run_networkaddress(mac: bytes, outdir: Path):
    with tempfile.TemporaryDirectory(dir=outdir) as td:
        os.chmod(td, 0o700)
        local = Path(td) / "wifi_mac.txt"
        fd = os.open(local, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "wb") as f:
            f.write((fmt_colon(mac) + "\n").encode("ascii"))
        for src, dst in ((SET_PS1, f"{SSH_HOST}:set_wifi_mac.ps1"), (local, f"{SSH_HOST}:wifi_mac.tmp")):
            if run(["scp", "-q", "--", str(src), dst]).returncode != 0:
                fail(f"scp {src.name} failed")
    script = """Set-ExecutionPolicy -Scope Process Bypass -Force
& (Join-Path $HOME 'set_wifi_mac.ps1') -MacFile (Join-Path $HOME 'wifi_mac.tmp')
Remove-Item -LiteralPath (Join-Path $HOME 'wifi_mac.tmp') -Force
"""
    print(ssh_ps(script))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    mx = ap.add_mutually_exclusive_group(required=True)
    mx.add_argument("--from-android", action="store_true")
    mx.add_argument("--to-windows", action="store_true")
    ap.add_argument("--serial", help="adb serial (default: the single non-ignored device)")
    ap.add_argument("--outdir", default=str(DEFAULT_OUT))
    ap.add_argument("--force", action="store_true", help="replace differing existing files")
    ap.add_argument("--allow-local", action="store_true", help="accept locally administered MACs")
    ap.add_argument("--format", choices=["colon", "hex12"], default="colon")
    ap.add_argument("--networkaddress", action="store_true",
                    help="--to-windows: use set_wifi_mac.ps1 NetworkAddress instead of macaddress.txt")
    args = ap.parse_args()
    if args.from_android:
        mode_from_android(args)
    else:
        mode_to_windows(args)


if __name__ == "__main__":
    main()
