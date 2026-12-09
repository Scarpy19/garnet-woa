#!/usr/bin/env python3
"""Reproduce G80's USB host edits on the pinned upstream binary."""
import hashlib
import json
import os
from pathlib import Path
import sys
import tempfile

if len(sys.argv) != 2:
    sys.exit("usage: patch-usb-host.py PATH_TO_UsbConfigDxe.efi")

path = Path(sys.argv[1])
data = bytearray(path.read_bytes())
config = json.loads((Path(__file__).resolve().parent / "usb-host.json").read_text())
if hashlib.sha256(data).hexdigest() != config["original_sha256"]:
    sys.exit("unexpected UsbConfigDxe.efi: refusing to patch")

for offset, value in config["edits"]:
    data[offset] = value
if hashlib.sha256(data).hexdigest() != config["patched_sha256"]:
    sys.exit("patched UsbConfigDxe.efi hash mismatch")

fd, temporary = tempfile.mkstemp(dir=path.parent, prefix=".usb-host-")
try:
    with os.fdopen(fd, "wb") as out:
        out.write(data)
    os.chmod(temporary, path.stat().st_mode)
    os.replace(temporary, path)
finally:
    if os.path.exists(temporary):
        os.unlink(temporary)
