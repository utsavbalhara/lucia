"""Tests of clippy_ratchet.py (python -m unittest discover ci/lucia)."""

import json
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(__file__))
import clippy_ratchet  # noqa: E402


def message(file, line, code, level="warning"):
    return json.dumps(
        {
            "reason": "compiler-message",
            "message": {
                "level": level,
                "message": "m",
                "code": {"code": code} if code else None,
                "spans": [{"is_primary": True, "file_name": file, "line_start": line, "column_start": 1}],
            },
        }
    )


class Ratchet(unittest.TestCase):
    def write(self, lines, finished=True):
        f = tempfile.NamedTemporaryFile("w", delete=False, suffix=".json")
        if finished:
            lines = lines + [json.dumps({"reason": "build-finished", "success": True})]
        f.write("\n".join(lines) + "\n")
        f.close()
        self.addCleanup(os.unlink, f.name)
        return f.name

    def baseline(self, lines):
        path = tempfile.mktemp(suffix=".json")
        self.addCleanup(lambda: os.path.exists(path) and os.unlink(path))
        self.assertEqual(clippy_ratchet.main(["x", self.write(lines), path, "--update"]), 0)
        return path

    def test_same_warnings_pass(self):
        lines = [message("a.rs", 1, "clippy::precedence"), message("b.rs", 2, "dead_code")]
        base = self.baseline(lines)
        self.assertEqual(clippy_ratchet.main(["x", self.write(lines), base]), 0)

    def test_moved_lines_pass(self):
        base = self.baseline([message("a.rs", 1, "clippy::precedence")])
        self.assertEqual(clippy_ratchet.main(["x", self.write([message("a.rs", 40, "clippy::precedence")]), base]), 0)

    def test_a_new_warning_fails(self):
        base = self.baseline([message("a.rs", 1, "clippy::precedence")])
        now = [message("a.rs", 1, "clippy::precedence"), message("a.rs", 9, "clippy::precedence")]
        self.assertEqual(clippy_ratchet.main(["x", self.write(now), base]), 1)

    def test_a_new_lint_in_a_new_file_fails(self):
        base = self.baseline([message("a.rs", 1, "clippy::precedence")])
        now = [message("a.rs", 1, "clippy::precedence"), message("new.rs", 3, "unused_variables")]
        self.assertEqual(clippy_ratchet.main(["x", self.write(now), base]), 1)

    def test_fewer_warnings_pass(self):
        base = self.baseline([message("a.rs", 1, "dead_code"), message("a.rs", 2, "dead_code")])
        self.assertEqual(clippy_ratchet.main(["x", self.write([message("a.rs", 1, "dead_code")]), base]), 0)

    def test_one_warning_seen_by_two_targets_counts_once(self):
        base = self.baseline([message("a.rs", 1, "dead_code")])
        twice = [message("a.rs", 1, "dead_code"), message("a.rs", 1, "dead_code")]
        self.assertEqual(clippy_ratchet.main(["x", self.write(twice), base]), 0)

    def test_a_hard_error_without_a_code_fails(self):
        base = self.baseline([])
        self.assertEqual(clippy_ratchet.main(["x", self.write([message("a.rs", 5, None, level="error")]), base]), 1)

    def test_cargo_that_never_built_fails(self):
        base = self.baseline([message("a.rs", 1, "dead_code")])
        self.assertEqual(clippy_ratchet.main(["x", self.write([], finished=False), base]), 1)

    def test_windows_paths_match_baseline_paths(self):
        base = self.baseline([message("crates/x/src/a.rs", 1, "dead_code")])
        self.assertEqual(clippy_ratchet.main(["x", self.write([message("crates\\x\\src\\a.rs", 1, "dead_code")]), base]), 0)


if __name__ == "__main__":
    unittest.main()
