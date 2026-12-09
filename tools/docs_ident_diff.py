#!/usr/bin/env python3
"""Identifier-loss check for doc rewrites/merges.

Usage: python3 -I tools/docs_ident_diff.py OLD_DIR NEW_DIR [--live DIR ...]
Extracts identifiers (hex, hashes, GUIDs, file names, boot tags, IRQ/GSIV numbers)
from all *.md under OLD_DIR and reports those absent from every *.md under NEW_DIR
and the optional --live dirs/files. Output: one line per lost identifier with the old file(s).
"""
import re, sys, pathlib

PAT = re.compile(
    r"\{?[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\}?"  # GUID
    r"|\{[0-9A-Fa-f]{8}-?…?\}"                                                          # short GUID
    r"|\b[0-9a-f]{8,64}\b(?=…)?"                                                        # hash/prefix
    r"|\b0x[0-9A-Fa-f]+\b"                                                              # hex
    r"|\b[A-Za-z0-9_\-]+\.(?:sys|inf|dsl|aml|img|efi|c|h|py|sh|ps1|md|cat|cmm)\b"       # files
    r"|\bG\d{1,2}[a-d]?\b"                                                              # boot tags
    r"|\b(?:QCOM|GRNT|FTTS)[0-9A-F]{4}\b"                                               # HIDs
)

def idents(paths):
    out = {}
    for p in paths:
        for f in ([p] if p.is_file() else p.rglob("*.md")):
            for m in PAT.findall(f.read_text(errors="replace")):
                out.setdefault(m.lower().strip("{}"), set()).add(f.name)
    return out

def main(a):
    if len(a) < 2:
        sys.exit(__doc__)
    live = [pathlib.Path(x) for x in a[a.index("--live") + 1:]] if "--live" in a else []
    old = idents([pathlib.Path(a[0])])
    new = idents([pathlib.Path(a[1])] + live)
    lost = sorted(k for k in old if k not in new)
    for k in lost:
        print(f"{k}\t{','.join(sorted(old[k]))}")
    print(f"# old={len(old)} new={len(new)} lost={len(lost)}", file=sys.stderr)

if __name__ == "__main__":
    main(sys.argv[1:])
