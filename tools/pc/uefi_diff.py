#!/usr/bin/env python3
"""List the firmware modules that differ between two Mu-garnet boot images.

Usage: python3 -I tools/pc/uefi_diff.py UEFIEXTRACT OLD.img NEW.img
UEFIEXTRACT: LongSoft UEFIExtract 0.40.0 (docs/informes/DEV_TOOLING.md). Images are only read; work files are temporary.
A changed binary does not prove a changed function.
"""
import hashlib
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import zlib


def modules(tool, image, work):
    data = image.read_bytes()
    if data[:8] != b"ANDROID!":
        sys.exit(f"{image}: not an Android boot image")
    size, page = struct.unpack_from("<I", data, 8)[0], struct.unpack_from("<I", data, 36)[0]
    firmware = zlib.decompressobj(31).decompress(data[page:page + size])
    start = firmware.find(b"_FVH") - 40  # signature offset inside the volume header
    if start < 0:
        sys.exit(f"{image}: no firmware volume")
    volume = work / "image.fv"
    volume.write_bytes(firmware[start:])
    subprocess.run([tool, volume.name, "all"], cwd=work, check=True, timeout=60, stdout=subprocess.DEVNULL)
    xhci = next(work.rglob("* XhciDxe"), None)
    if xhci is None:
        sys.exit(f"{image}: XhciDxe not found, extraction failed")
    # Names start with their index in the volume: an inserted module also shifts the later ones.
    return {p.name: hashlib.sha256((p / "body.bin").read_bytes()).digest() for p in xhci.parent.iterdir()
            if (p / "body.bin").exists() and "free space" not in p.name.lower()}


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    tool, found = str(Path(sys.argv[1]).resolve()), []
    for image in map(Path, sys.argv[2:]):
        with tempfile.TemporaryDirectory() as work:
            found.append(modules(tool, image, Path(work)))
    old, new = found
    changed = sorted((n for n in old.keys() | new.keys() if old.get(n) != new.get(n)), key=lambda n: int(n.split()[0]))
    print(f"{len(old)} -> {len(new)} modules, {len(changed)} differ")
    for name in changed:
        print("added  " if name not in old else "removed" if name not in new else "changed", name)


if __name__ == "__main__":
    main()
