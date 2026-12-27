#!/usr/bin/env python3
"""Check live docs: links, anchors, cited repo paths, hidden <placeholders>, and image hashes in docs/STATUS.md.

Usage: python3 -I tools/docs_check.py
Prints one line per problem; exit 1 if any. External URLs: lychee (docs/informes/DEV_TOOLING.md). Docs over their size target only warn. Missing maintainer-only evidence
(collect/, dumps/, ...) is a problem only when that directory exists here. It is
counted as removed on purpose when docs/archive/REMOVED.md names it or the citation
is followed by "(archived ..." or "(deleted ...".
"""
import hashlib
from pathlib import Path
import re
import subprocess
import sys
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]
PRIVATE = ("collect", "dumps", "sources", "patches", "downloads", "docs/archive", "docs/refs")
# Size targets in KiB, from docs/DOCS_PROCESS.md section 1.
LIMITS = {"AGENTS.md": 8, "docs/INDEX.md": 8, "docs/STATUS.md": 5}
LINK = re.compile(r"\]\(([^)\s]+)|^ {0,3}\[[^\]^]+\]:\s+(\S+)|<(?:img|a)\b[^>]*?\b(?:src|href)=[\"']([^\"']+)")
# A code span may continue on the next line, but not after a blank one.
CODE = re.compile(r"(?<!`)(`+)(?!`)(?:(?!\n[ \t]*\n).)+?(?<!`)\1(?!`)", re.S)
# GitHub drops unknown tags, so an unquoted <placeholder> is invisible to the reader.
HIDDEN = re.compile(r"(?<!\\)<(?!/?(?:a|b|br|code|details|div|em|h[1-6]|hr|i|img|kbd|li|ol|p|picture|source|strong|sub|summary|sup|table|tbody|td|th|thead|tr|ul)\b)[A-Za-z][\w -]*>")
CITED = re.compile(r"`((?:docs|tools|uefi|drivers(?!/(?:gpu/drm|hwspinlock))|collect|dumps|sources|patches|downloads)/[\w./-]+)`(\s*\((?:archived|deleted))?")
IMAGE = re.compile(r"^\| `(g\w+)` \| `([0-9a-f]{64})`", re.M)


def prose(doc):
    """Yield (number, line) outside fenced code blocks."""
    fence = None
    for number, line in enumerate(doc.read_text(encoding="utf-8").splitlines(), 1):
        mark = re.match(r"\s*(?:[-*>]\s+|\d+\.\s+)?(`{3,}|~{3,})", line)
        if fence:
            if mark and mark[1].startswith(fence) and not line.strip().strip(fence[0]):
                fence = None
        elif mark:
            fence = mark[1]
        else:
            yield number, line


def anchors(doc, cache={}):
    """GitHub heading ids and explicit HTML ids of a document."""
    if doc not in cache:
        cache[doc], seen = set(), {}
        for _, line in prose(doc):
            cache[doc].update(re.findall(r"<[^>]+\b(?:id|name)=[\"']([^\"']+)", line))
            if heading := re.match(r" {0,3}#{1,6}\s+(.+?)(?:\s+#+)?\s*$", line):
                text = re.sub(r"!?\[([^\]]*)\]\([^)]*\)", r"\1", heading[1])
                slug = re.sub(r"[^\w\- ]", "", text.lower()).replace(" ", "-")
                count = seen[slug] = seen.get(slug, -1) + 1
                cache[doc].add(f"{slug}-{count}" if count else slug)
    return cache[doc]


def main():
    docs = [ROOT / n for n in ("AGENTS.md", "README.md", "GLOSSARY.md", "uefi/README.md")]
    for folder in ("docs", "docs/informes", "docs/adr"):
        docs += sorted((ROOT / folder).glob("*.md"))
    for folder in ("drivers", "tools"):
        docs += sorted((ROOT / folder).glob("**/*.md"))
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
            for target, noted in CITED.findall(line):
                target = target.rstrip("/.")
                top = next((p for p in PRIVATE if (target + "/").startswith(p + "/")), None)
                if (ROOT / target).exists() or (top and not (ROOT / top).exists()):
                    continue
                # A public clone lacks what git ignores: private or generated files.
                if not (ROOT / "collect").exists() and not subprocess.run(
                        ["git", "-C", str(ROOT), "check-ignore", target, target + "/"], capture_output=True).returncode:
                    continue
                if noted or any(f"{part}`" in removed or f"{part}/`" in removed
                       for part in ("/".join(target.split("/")[:n]) for n in range(2, target.count("/") + 2))):
                    known += 1
                    continue
                problems.append(f"{name}:{number} path {target}")
        text = dict(prose(doc))
        text = "\n".join(text.get(n, "") for n in range(1, max(text, default=0) + 1))
        for number, line in enumerate(CODE.sub(lambda m: "``" + "\n" * m[0].count("\n"), text).splitlines(), 1):
            for hidden in HIDDEN.findall(line):
                problems.append(f"{name}:{number} hidden {hidden}, quote it with backticks")
            for target in map("".join, LINK.findall(line)):
                if re.match(r"[a-zA-Z][\w+.-]*:", target):
                    continue
                path, _, anchor = unquote(target).partition("#")
                linked = doc.parent / path if path else doc
                if not linked.exists():
                    problems.append(f"{name}:{number} link {target}")
                elif anchor and linked.suffix == ".md" and anchor not in anchors(linked):
                    problems.append(f"{name}:{number} anchor {target}")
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
