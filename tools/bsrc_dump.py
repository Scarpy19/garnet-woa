#!/usr/bin/env python3
"""Decode Qualcomm AeoB ('ACPI_EVALUATE_OUTPUT_BUFFER') binaries such as BSRC_*.bin.

Run with: python3 -I tools/bsrc_dump.py [options] FILE [FILE ...]

Format (validated against MSMTools/AeoBUtils AeoBParser.cs, commit 576fe40):
  header: 'AeoB' | u32 total length | u32 count of top-level packages
  record: u16 type | u16 payload length | payload | padding to 4 bytes if len < 4
  type 0 = ACPI integer (2/4/8 bytes LE), 1 = ASCII string with NUL,
  2 = buffer, 3 = package (recursively parsed), 4 = package EX (unsupported).
No ACPI AML byte codes, names or term objects are stored: this is the post-
evaluation argument tree, i.e. the binary image of the AML Package() values
returned by _DSM/_DSD-style PEP configuration methods.
"""

import argparse
import json
import struct
import sys
from dataclasses import dataclass, field

MAGIC = b"AeoB"
T_INT, T_STR, T_BUF, T_PKG, T_PKgex = range(5)
TYPE_NAMES = {0: "INTEGER", 1: "STRING", 2: "BUFFER", 3: "PACKAGE", 4: "PACKAGE_EX"}


class FormatError(Exception):
    pass


@dataclass
class Node:
    type: int
    value: object
    off: int
    end: int
    children: list = field(default_factory=list)


def _pad(length):
    return 4 - length if length < 4 else 0


def parse_records(data, off, end, depth=0):
    if depth > 64:
        raise FormatError(f"nesting too deep at {off:#x}")
    nodes = []
    while off < end:
        if off + 4 > end:
            raise FormatError(f"truncated record header at {off:#x}")
        rtype, length = struct.unpack_from("<HH", data, off)
        start = off
        off += 4
        if off + length > end:
            raise FormatError(f"payload of type {rtype} at {start:#x} overruns {end:#x}")
        raw = data[off:off + length]
        pad = _pad(length)
        if off + length + pad > end:
            raise FormatError(f"padding at {start:#x} overruns {end:#x}")
        if any(data[off + length:off + length + pad]):
            raise FormatError(f"non-zero padding at {start:#x}")
        off += length + pad
        if rtype == T_INT:
            if length not in (2, 4, 8):
                raise FormatError(f"bad integer length {length} at {start:#x}")
            value = int.from_bytes(raw, "little")
            children = []
        elif rtype == T_STR:
            if not raw.endswith(b"\x00") or b"\x00" in raw[:-1]:
                raise FormatError(f"bad string at {start:#x}: {raw!r}")
            try:
                value = raw[:-1].decode("ascii")
            except UnicodeDecodeError as exc:
                raise FormatError(f"non-ASCII string at {start:#x}: {exc}") from exc
            children = []
        elif rtype == T_BUF:
            value = raw.hex()
            children = []
        elif rtype == T_PKG:
            value = None
            children = parse_records(data, start + 4, start + 4 + length, depth + 1)
        else:
            raise FormatError(f"unknown type {rtype} at {start:#x}")
        nodes.append(Node(rtype, value, start, off, children))
    if off != end:
        raise FormatError(f"record stream ended at {off:#x}, expected {end:#x}")
    return nodes


def parse_file(path):
    data = open(path, "rb").read()
    if len(data) < 12 or data[:4] != MAGIC:
        raise FormatError(f"{path}: not an AeoB file")
    total, count = struct.unpack_from("<II", data, 4)
    if total != len(data):
        raise FormatError(f"{path}: header length {total} != file size {len(data)}")
    roots = parse_records(data, 12, len(data))
    if len(roots) != count:
        raise FormatError(f"{path}: header count {count} != parsed {len(roots)}")
    return data, roots


def is_pkg(node):
    return node is not None and node.type == T_PKG


def label(node):
    if node.type == T_INT:
        return f"0x{node.value:016x}"
    if node.type == T_STR:
        return f'"{node.value}"'
    if node.type == T_BUF:
        return f"Buffer (0x{len(node.value) // 2:x}) {{ {node.value} }}"
    return "Package ()"


def fmt(node, ind=0, offsets=False):
    lead = " " * ind
    if node.type != T_PKG:
        suffix = f"  @{node.off:#06x}" if offsets else ""
        return lead + label(node) + "," + suffix
    lines = [lead + "Package () {" + (f"  @{node.off:#06x}" if offsets else "")]
    for child in node.children:
        lines.append(fmt(child, ind + 4, offsets))
    lines.append(lead + "},")
    return "\n".join(lines)


def devices(roots):
    out = []
    for node in roots:
        ch = node.children
        if not (is_pkg(node) and len(ch) >= 2 and ch[0].type == T_STR
                and ch[0].value == "DEVICE"):
            continue
        # Some packages insert an integer DEVICE flags field before the path.
        path = next((c.value for c in ch[1:3]
                     if c.type == T_STR and c.value.startswith("\\")), None)
        if path is None:
            raise FormatError(f"DEVICE at {node.off:#x} has no ACPI path")
        out.append((path, node))
    return out


def semantic(node, ind=0):
    """Render known PEP resource kinds with named operands."""
    lead = " " * ind
    ch = node.children
    if not is_pkg(node) or not ch or ch[0].type != T_STR:
        return fmt(node, ind)
    kind = ch[0].value
    if kind not in ("CLOCK", "BUSARB", "TLMMGPIO", "FOOTSWITCH", "NPARESOURCE",
                    "PMICVREGVOTE", "PMICGPIO", "PMICVREG"):
        return fmt(node, ind)
    lines = [lead + kind + " {"]
    for arg in ch[1:]:
        lines.append(fmt(arg, ind + 4))
    if kind == "BUSARB" and len(ch) == 2 and is_pkg(ch[1]) and len(ch[1].children) == 5:
        a = ch[1].children
        lines.append(lead + f"    => class={a[0].value} master={a[1].value} "
                            f"slave={a[2].value} ib={a[3].value} ab={a[4].value}")
    if kind == "CLOCK" and len(ch) == 2 and is_pkg(ch[1]) and len(ch[1].children) >= 2:
        a = ch[1].children
        lines.append(lead + f"    => clock={a[0].value} level={a[1].value}")
    if kind == "TLMMGPIO" and len(ch) == 2 and is_pkg(ch[1]):
        a = ch[1].children
        vals = [x.value for x in a if x.type == T_INT]
        lines.append(lead + f"    => pin={vals[0] if vals else '?'} fields={vals[1:]}")
    lines.append(lead + "}")
    return "\n".join(lines)


def to_json(node):
    if node.type == T_PKG:
        return {"type": TYPE_NAMES[node.type], "offset": node.off,
                "children": [to_json(c) for c in node.children]}
    return {"type": TYPE_NAMES[node.type], "offset": node.off,
            "value": node.value if node.type != T_BUF else "0x" + node.value}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("files", nargs="+", help="AeoB binary(s) to decode")
    ap.add_argument("--device", action="append", default=[],
                    help="dump only this ACPI path (repeatable)")
    ap.add_argument("--json", action="store_true", help="emit JSON tree")
    ap.add_argument("--summary", action="store_true", help="list DEVICE entries only")
    ap.add_argument("--validate-only", action="store_true", help="no tree output")
    ap.add_argument("--semantic", action="store_true", help="annotate known resource kinds")
    ap.add_argument("--offsets", action="store_true", help="show record offsets")
    args = ap.parse_args(argv)
    failed = False
    for path in args.files:
        try:
            data, roots = parse_file(path)
            devs = devices(roots)
        except (FormatError, OSError) as exc:
            print(f"ERROR {path}: {exc}", file=sys.stderr)
            failed = True
            continue
        print(f"# {path}: {len(data)} bytes, {len(roots)} packages, {len(devs)} DEVICE entries")
        if args.summary:
            for name, node in devs:
                print(f"  {name}  @{node.off:#06x}  payload={node.end - node.off - 4} bytes")
        elif not args.validate_only:
            if args.json:
                print(json.dumps([to_json(d[1]) for d in devs], indent=2))
            else:
                for name, node in devs:
                    if args.device and name not in args.device:
                        continue
                    print(f"// DEVICE {name} @{node.off:#x}")
                    if args.semantic:
                        print("\n".join(semantic(c, 0) for c in node.children))
                    else:
                        print(fmt(node, 0, args.offsets))
        if not args.validate_only:
            print(f"# OK: all {len(devs)} DEVICE entries parsed without errors")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
