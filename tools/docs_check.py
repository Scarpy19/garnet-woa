#!/usr/bin/env python3
"""Check live docs: links, cited repo paths, and image hashes in docs/STATUS.md.

Usage: python3 -I tools/docs_check.py
Prints one line per problem; exit 1 if any. Docs over their size target only warn. Missing maintainer-only evidence
(collect/, dumps/, ...) is a problem only when that directory exists here. It is
counted as removed on purpose when docs/archive/REMOVED.md names it or the citation
is followed by "(archived ..." or "(deleted ...".
"""
import hashlib
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
PRIVATE = ("collect", "dumps", "sources", "patches", "downloads", "docs/archive")
# Size targets in KiB, from docs/DOCS_PROCESS.md section 1.
LIMITS = {"AGENTS.md": 8, "docs/INDEX.md": 8, "docs/STATUS.md": 5}
LINK = re.compile(r"\]\(([^)#\s]+)")
CITED = re.compile(r"`((?:docs|tools|uefi|drivers(?!/gpu/drm)|collect|dumps|sources|patches|downloads)/[\w./-]+)`(\s*\((?:archived|deleted))?")
IMAGE = re.compile(r"^\| `(g\w+)` \| `([0-9a-f]{64})`", re.M)


def main():
    docs = [ROOT / n for n in ("AGENTS.md", "README.md", "GLOSSARY.md", "uefi/README.md")]
    for folder in ("docs", "docs/informes", "docs/adr"):
        docs += sorted((ROOT / folder).glob("*.md"))
    manifest = ROOT / "docs/archive/REMOVED.md"
    removed = manifest.read_text(encoding="utf-8") if manifest.exists() else ""
    problems, known = [], 0
    paths = ROOT / "collect/paths.tsv"
    moved = dict(line.split("\t") for line in paths.read_text().splitlines()) if paths.exists() else {}
    for old, new in moved.items():
        if not (ROOT / new).exists():
            problems.append(f"missing destination {old} -> {new}")
    for doc in filter(Path.exists, docs):
        name = doc.relative_to(ROOT)
        limit = LIMITS.get(name.as_posix(), 8 if doc.parent.name == "informes" else None)
        size = doc.stat().st_size / 1024
        if limit and size > limit:
            print(f"warning: {name} is {size:.1f} KiB, target {limit}", file=sys.stderr)
        for number, line in enumerate(doc.read_text(encoding="utf-8").splitlines(), 1):
            for prefix in re.findall(r"collect/[\w.-]+", line):
                if prefix in moved and not re.search(r"\((?:archived|deleted)", line):
                    problems.append(f"{name}:{number} {prefix} moved to {moved[prefix]}")
            for target in LINK.findall(line):
                if "://" not in target and not target.startswith("mailto:") and not (doc.parent / target).exists():
                    problems.append(f"{name}:{number} link {target}")
            for target, noted in CITED.findall(line):
                target = target.rstrip("/.")
                top = next((p for p in PRIVATE if target.startswith(p + "/")), None)
                if (ROOT / target).exists() or (top and not (ROOT / top).exists()):
                    continue
                if noted or any(f"{part}`" in removed or f"{part}/`" in removed
                       for part in ("/".join(target.split("/")[:n]) for n in range(2, target.count("/") + 2))):
                    known += 1
                    continue
                problems.append(f"{name}:{number} path {target}")
    images = ROOT / "sources/Mu-Silicium-v4.1"
    if images.exists():
        status = (ROOT / "docs/STATUS.md").read_text(encoding="utf-8")
        rows = IMAGE.findall(status)
        tags = re.findall(r"^\| `(g\d\w*)`", status, re.M)
        if not rows or tags != [row[0] for row in rows] or len(tags) != len(set(tags)):
            problems.append(f"docs/STATUS.md missing, duplicate or invalid image hashes: {tags}")
        for image in sorted(images.glob("Mu-garnet-g[0-9]*.img")):
            if image.stem.removeprefix("Mu-garnet-") not in tags:
                print(f"warning: uncatalogued image {image.name}", file=sys.stderr)
        for tag, expected in rows:
            image = images / f"Mu-garnet-{tag}.img"
            if not image.exists():
                problems.append(f"docs/STATUS.md image {tag} not on disk")
            elif hashlib.sha256(image.read_bytes()).hexdigest() != expected:
                problems.append(f"docs/STATUS.md image {tag} hash mismatch")
    print(*problems, sep="\n")
    print(f"{len(problems)} problems, {known} paths removed on purpose", file=sys.stderr)
    return bool(problems)


if __name__ == "__main__":
    sys.exit(main())
