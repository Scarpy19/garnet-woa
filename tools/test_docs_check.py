#!/usr/bin/env python3
"""Regression checks for live docs and identifier extraction.

Usage: python3 -I tools/test_docs_check.py
"""
import contextlib
import importlib.util
import io
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("docs_check", Path(__file__).with_name("docs_check.py"))
docs_check = importlib.util.module_from_spec(spec)
spec.loader.exec_module(docs_check)


class DocumentChecks(unittest.TestCase):
    def test_missing_destination_is_reported(self):
        with tempfile.TemporaryDirectory() as root:
            docs_check.ROOT = Path(root)
            Path(root, "collect").mkdir()
            Path(root, "collect/paths.tsv").write_text("collect/old\tcollect/new\n")
            out = io.StringIO()
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(io.StringIO()):
                self.assertTrue(docs_check.main())
            self.assertIn("missing destination", out.getvalue())

    def test_bad_image_row_cannot_skip_verification(self):
        with tempfile.TemporaryDirectory() as root:
            docs_check.ROOT = Path(root)
            (Path(root) / "sources/Mu-Silicium-v4.1").mkdir(parents=True)
            status = Path(root) / "docs/STATUS.md"
            status.parent.mkdir()
            status.write_text("| `g109` | `broken` | trial |\n")
            with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                self.assertTrue(docs_check.main())

    def test_three_digit_boot_tags_survive_curation(self):
        spec = importlib.util.spec_from_file_location("ident", Path(__file__).with_name("docs_ident_diff.py"))
        ident = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(ident)
        self.assertEqual(ident.PAT.findall("G48 G109 G123a"), ["G48", "G109", "G123a"])

    def test_inventory_detects_missing_or_malformed_image_rows(self):
        with tempfile.TemporaryDirectory() as root:
            docs_check.ROOT = Path(root)
            images = Path(root, "sources/Mu-Silicium-v4.1")
            images.mkdir(parents=True)
            (images / "Mu-garnet-g109.img").write_bytes(b"")
            status = Path(root, "docs/STATUS.md")
            status.parent.mkdir()
            status.write_text("| `g109` | `short` | test |\n")
            out = io.StringIO()
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(io.StringIO()):
                self.assertTrue(docs_check.main())
            self.assertIn("g109", out.getvalue())

    def test_retired_prefix_cannot_be_hidden_by_removal_log(self):
        with tempfile.TemporaryDirectory() as root:
            docs_check.ROOT = Path(root)
            Path(root, "collect/new").mkdir(parents=True)
            Path(root, "collect/paths.tsv").write_text("collect/old\tcollect/new\n")
            Path(root, "docs/archive").mkdir(parents=True)
            Path(root, "docs/archive/REMOVED.md").write_text("`collect/old/`")
            Path(root, "docs/INDEX.md").write_text("Consult collect/old/review.md")
            out = io.StringIO()
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(io.StringIO()):
                self.assertTrue(docs_check.main())
            self.assertIn("collect/new", out.getvalue())

    def test_only_docs_over_target_warn(self):
        sizes = {
            "AGENTS.md": 8 * 1024,  # exactly at the target
            "docs/STATUS.md": 5 * 1024 + 1,
            "docs/informes/BIG.md": 8 * 1024 + 1,
            "docs/informes/SMALL.md": 10,
            "docs/GUIDE.md": 20 * 1024,  # no target
        }
        with tempfile.TemporaryDirectory() as root:
            docs_check.ROOT = Path(root)
            for name, size in sizes.items():
                path = Path(root, name)
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("x" * size, encoding="utf-8")
            err = io.StringIO()
            with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(err):
                failed = docs_check.main()
        warned = [line.split()[1] for line in err.getvalue().splitlines() if line.startswith("warning:")]
        self.assertEqual(warned, ["docs/STATUS.md", "docs/informes/BIG.md"])
        self.assertFalse(failed)

    def test_links_anchors_and_hidden_placeholders(self):
        with tempfile.TemporaryDirectory() as root:
            docs_check.ROOT = Path(root)
            Path(root, "docs").mkdir()
            Path(root, "docs/B.md").write_text("# B\n## Two *words*, `x`\n## Same\n## Same\n```\n# no\n```\n")
            Path(root, "README.md").write_text(
                "[a](docs/B.md#two-words-x) [b](docs/B.md#same-1) [c](https://example.com/#z) `<quoted>` <br> \\<escaped>\n"
                "```\n<fenced> [x](gone.md)\n```\n"
                "[d](docs/B.md#no) [e](#gone)\n[f]: docs/C.md\n<img src=\"no.png\">\nuse <serial>\n`two\n<lines>` ok\n")
            out = io.StringIO()
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(io.StringIO()):
                self.assertTrue(docs_check.main())
            self.assertEqual(out.getvalue().splitlines(), [
                "README.md:5 anchor docs/B.md#no", "README.md:5 anchor #gone", "README.md:6 link docs/C.md",
                "README.md:7 link no.png", "README.md:8 hidden <serial>, quote it with backticks"])


if __name__ == "__main__":
    unittest.main()
