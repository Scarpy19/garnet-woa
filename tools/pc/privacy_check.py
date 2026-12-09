#!/usr/bin/env python3
"""Check staged content, or explicitly named working-tree files, for privacy risks."""

import ipaddress
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
LIMIT = 5 * 1024 * 1024
# Public GitHub owner; publishing this configured identity is intentional.
PUBLIC_KEYS = {"WIN_SSH_USER"}
# Non-personal addresses: zero MAC; Qualcomm stock shared BT default.
PUBLIC_MACS = {"00:00:00:00:00:00", "00:03:1E:4D:E9:C1"}
PATTERNS = {
    "home": re.compile("/" + "home/[^/\\s'\\\"<>]+"),
    "email": re.compile(r"(?<![\w.+-])[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}"),
    "mac": re.compile(r"(?<![0-9A-Fa-f:])(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}(?![0-9A-Fa-f:])"),
    "ip": re.compile(r"(?<![\d.])(?:\d{1,3}\.){3}\d{1,3}(?![\d.])"),
}
PRIVATE_NETS = tuple(map(ipaddress.ip_network, (
    ".".join(("10", "0", "0", "0")) + "/8",
    ".".join(("172", "16", "0", "0")) + "/12",
    ".".join(("192", "168", "0", "0")) + "/16",
)))


def local_values():
    path = ROOT / "tools/local.env"
    if not path.exists():
        return []
    values = []
    for line in path.read_text(encoding="utf-8").splitlines():
        match = re.match(r"\s*(?:export\s+)?([A-Za-z_]\w*)\s*=\s*(.*)", line)
        if not match:
            continue
        if match[1] in PUBLIC_KEYS:
            continue
        try:
            parts = shlex.split(match[2], comments=True)
        except ValueError:
            raise ValueError("invalid tools/local.env") from None
        if len(parts) > 1:
            raise ValueError("unsupported tools/local.env assignment")
        if parts and parts[0]:
            value = parts[0].lower()
            values.append(value)
            octets = re.split(r"[:-]", value)
            if len(octets) == 6 and all(re.fullmatch(r"[0-9a-f]{2}", o) for o in octets):
                # Also catch dash/compact/byte-reversed forms (NVM, HAL logs).
                values += ["-".join(octets), "".join(octets), "".join(reversed(octets))]
    return values


def git(*args):
    return subprocess.check_output(["git", "-C", str(ROOT), *args])


def main():
    staged = len(sys.argv) == 1
    names = (os.fsdecode(p) for p in git("diff", "--cached", "--name-only", "--diff-filter=ACMR", "-z").split(b"\0") if p) if staged else iter(sys.argv[1:])
    values = local_values()
    failed = False
    for name in names:
        try:
            data = git("show", ":" + name) if staged else Path(name).read_bytes()
        except (OSError, subprocess.CalledProcessError):
            print(f"{name}:0:read-error")
            failed = True
            continue
        if len(data) > LIMIT:
            print(f"{name}:0:oversize")
            failed = True
        try:
            text = data.decode("utf-8")
            if "\0" in text:
                raise UnicodeError
        except UnicodeError:
            print(f"{name}:0:binary")
            failed = True
            continue
        for number, line in enumerate(text.splitlines(), 1):
            kinds = set()
            if any(value in line.lower() for value in values):
                kinds.add("local-env")
            for kind, pattern in PATTERNS.items():
                for match in pattern.finditer(line):
                    value = match.group()
                    if re.search(r"<[^<>]*$", line[:match.start()]) and re.match(r"[^<>]*>", line[match.end():]):
                        continue
                    if kind == "email" and value.lower().endswith("@users.noreply.github.com"):
                        continue
                    if kind == "mac" and value.upper() in PUBLIC_MACS:
                        continue
                    if kind == "ip":
                        try:
                            if not any(ipaddress.ip_address(value) in net for net in PRIVATE_NETS):
                                continue
                        except ValueError:
                            continue
                    kinds.add(kind)
            for kind in sorted(kinds):
                print(f"{name}:{number}:{kind}")
                failed = True
    return int(failed)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"privacy-check:0:error ({type(error).__name__})", file=sys.stderr)
        sys.exit(2)
