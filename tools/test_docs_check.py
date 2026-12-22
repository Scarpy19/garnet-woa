#!/usr/bin/env python3
"""Size warnings of docs_check.py: over the target warns, never fails.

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


class SizeWarning(unittest.TestCase):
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


if __name__ == "__main__":
    unittest.main()
