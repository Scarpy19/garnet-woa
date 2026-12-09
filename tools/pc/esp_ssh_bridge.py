#!/usr/bin/env python3
"""Host side of the ESP32-C3 SSH tunnel (PC test twin of tools/win/esp_ssh_bridge.ps1).

bridge: serial frames <-> TCP target (default 127.0.0.1:22).
wifi:   store Wi-Fi creds in the ESP32 (reads env WIFI_SSID / WIFI_PASS).
Frame: A5 type ch lenLo lenHi data. Opens serial with default DTR/RTS (both high): no ESP reset.
Resetting the C3 via RTS while host->ESP data is pending wedges the USB OUT endpoint until replug.
"""
import argparse, os, socket, struct, sys, threading, time
from collections import defaultdict
from contextlib import nullcontext
import serial

MAXLEN = 1024
RX_WINDOW = 3072
FRAME_OVERHEAD = 5
# Half window so pings/control frames can progress while data is in flight.
CHUNK = RX_WINDOW // 2 - FRAME_OVERHEAD
capture = None


def open_port(dev):
    s = serial.Serial()
    s.port, s.baudrate, s.timeout, s.write_timeout = dev, 115200, 0.01, 2
    s.open()
    return s


def frame(t, ch, data=b""):
    return struct.pack("<BcBH", 0xA5, t, ch, len(data)) + data


def read_frames(ser, deadline=None):
    """Yield (type, ch, data); resync on 0xA5. Stops at deadline (time.time())."""
    buf = b""
    while deadline is None or time.time() < deadline:
        try:
            raw = ser.read(4096)
        except (serial.SerialException, OSError, TypeError):
            if not ser.is_open:
                return
            raise
        if raw and capture:
            capture.write(raw)
            capture.flush()
        buf += raw
        while True:
            i = buf.find(b"\xa5")
            if i < 0:
                buf = b""
                break
            buf = buf[i:]
            if len(buf) < 5:
                break
            t, ch, n = chr(buf[1]), buf[2], buf[3] | buf[4] << 8
            if n > MAXLEN or t not in "OCDRA":
                buf = buf[1:]
                continue
            if len(buf) < 5 + n:
                break
            yield t, ch, buf[5:5 + n]
            buf = buf[5 + n:]


def wifi(args):
    ssid, pw = os.environ.get("WIFI_SSID", ""), os.environ.get("WIFI_PASS", "")
    if not ssid:
        sys.exit("WIFI_SSID not set")
    ser = open_port(args.port)
    time.sleep(1)  # let pending heartbeat output drain
    ser.reset_input_buffer()
    ser.write(frame(b"W", 0, ssid.encode() + b"\0" + pw.encode()))
    for t, _, d in read_frames(ser, time.time() + 5):
        if t == "R":
            print("ESP reply:", d.decode(errors="replace"))
            return
    sys.exit("no reply")


def bridge(args):
    global capture
    if args.capture:
        capture = open(args.capture, "ab", buffering=0)
    ser = open_port(args.port)
    write_lock = threading.Lock()
    credit = threading.Condition()
    channel_locks = defaultdict(threading.Lock)
    inflight = 0
    socks = {}
    stopped = threading.Event()

    ready = threading.Event()  # ESP heartbeat seen: safe to write (writes during ESP boot stall the USB FIFO)

    def send(t, ch, data=b""):
        nonlocal inflight
        if stopped.is_set():
            return
        ready.wait()
        guard = channel_locks[ch] if t == b"D" else nullcontext()
        with guard:
            chunks = (data[i:i + CHUNK] for i in range(0, len(data), CHUNK))
            if not data:
                chunks = [b""]
            for chunk in chunks:
                packet = frame(t, ch, chunk)
                with credit:
                    while inflight + len(packet) > RX_WINDOW and not stopped.is_set():
                        credit.wait()
                    if stopped.is_set():
                        return
                    inflight += len(packet)
                try:
                    with write_lock:
                        n = ser.write(packet)
                    if n != len(packet):
                        raise serial.SerialTimeoutException(
                            f"short write {n}/{len(packet)}")
                except (serial.SerialTimeoutException, serial.SerialException) as e:
                    print(f"serial write failed: {e}", flush=True)
                    stopped.set()
                    with credit:
                        credit.notify_all()
                    ser.close()
                    return

    def acked(n):
        nonlocal inflight
        with credit:
            inflight = max(0, inflight - n)
            credit.notify_all()

    def pinger():
        while not stopped.is_set():
            send(b"P", 0)
            time.sleep(1)

    def pump(ch, s):
        try:
            while True:
                d = s.recv(MAXLEN)
                if not d:
                    break
                send(b"D", ch, d)
        except OSError:
            pass
        if socks.pop(ch, None) is s:
            send(b"C", ch)
        s.close()

    threading.Thread(target=pinger, daemon=True).start()
    host, port = args.target.rsplit(":", 1)
    try:
        session(read_frames(ser), acked, ready, socks, send, pump, host, port)
    finally:
        stopped.set()
        with credit:
            credit.notify_all()
        for s in list(socks.values()):
            s.close()
        ser.close()


def session(frames, acked, ready, socks, send, pump, host, port):
    for t, ch, d in frames:
        if t == "A" and ch == 0xFE and len(d) == 2:
            acked(d[0] | d[1] << 8)
        elif t == "R" and ch == 0xFF:
            state = d.decode(errors="replace")
            if "st3" in state and not ready.is_set():
                print("ESP:", d.decode(errors="replace"), flush=True)
                ready.set()
        elif t == "O":
            old = socks.pop(ch, None)
            if old:
                old.close()
            try:
                s = socket.create_connection((host, int(port)), 5)
                s.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            except OSError:
                threading.Thread(target=send, args=(b"C", ch), daemon=True).start()
                continue
            socks[ch] = s
            threading.Thread(target=pump, args=(ch, s), daemon=True).start()
            print(f"open ch{ch}", flush=True)
        elif t == "D" and ch in socks:
            try:
                socks[ch].sendall(d)
            except OSError as e:
                print(f"target send ch{ch} failed: {e}", flush=True)
        elif t == "C":
            s = socks.pop(ch, None)
            if s:
                s.close()
                print(f"close ch{ch}", flush=True)


ap = argparse.ArgumentParser()
ap.add_argument("cmd", choices=["bridge", "wifi"])
ap.add_argument("--port", default="/dev/ttyACM0")
ap.add_argument("--target", default="127.0.0.1:22")
ap.add_argument("--capture", help="append raw USB serial bytes to this file")
a = ap.parse_args()
if a.cmd == "wifi":
    wifi(a)
else:
    while True:  # reopen on any serial failure (ESP reset, USB stall, unplug)
        try:
            bridge(a)
        except (serial.SerialException, OSError) as e:
            print(f"serial lost: {e}; retry in 2 s", flush=True)
        time.sleep(2)
