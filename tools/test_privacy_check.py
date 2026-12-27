#!/usr/bin/env python3
"""Regression checks for privacy_check.py: identifiers next to punctuation must be reported.

Usage: python3 -I tools/test_privacy_check.py
"""
import contextlib
import importlib.util
import io
from pathlib import Path
import unittest
from unittest import mock

spec = importlib.util.spec_from_file_location("privacy_check", Path(__file__).parent / "pc/privacy_check.py")
privacy_check = importlib.util.module_from_spec(spec)
spec.loader.exec_module(privacy_check)

# Joined at run time so this file passes the check itself.
SAMPLES = {
    "ip": ".".join(("192", "168", "7", "50")),
    "mac": ":".join(("a4", "5e", "60", "01", "02", "03")),
    "email": "someone" + "@" + "example.com",
    "home": "/" + "home/someone",
}


def kinds(line):
    def contents(names, staged):
        yield "f", line.encode()
    contents.failed = False
    out = io.StringIO()
    with mock.patch.multiple(privacy_check, contents=contents, local_values=lambda: []), \
            mock.patch("sys.argv", ["x", "f"]), contextlib.redirect_stdout(out):
        privacy_check.main()
    return {row.rsplit(":", 1)[1] for row in out.getvalue().splitlines()}


class PrivacyChecks(unittest.TestCase):
    def test_punctuation_does_not_hide_identifiers(self):
        for kind, value in SAMPLES.items():
            for before, after in ("", ""), ("", "."), ("", ":"), ("mac:", ""), ("", ": error"), (".", ""), ("<", ">"), ("(", ")."):
                with self.subTest(kind=kind, before=before, after=after):
                    self.assertIn(kind, kinds(before + value + after))

    def test_placeholders_and_other_numbers_are_allowed(self):
        for line in ("<GARNET_BT_MAC>", "/home/<user>", "tool-v10.4.0.0.msi", "x <noreply@garnet.invalid>",
                     "8.8.8.8", ":".join(["0a"] * 8)):
            with self.subTest(line=line):
                self.assertEqual(kinds(line), set())


if __name__ == "__main__":
    unittest.main()
