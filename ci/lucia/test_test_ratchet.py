"""Tests of test_ratchet.py (python -m unittest discover ci/lucia)."""

import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(__file__))
import test_ratchet  # noqa: E402

LOG = r"""
2026-11-28T08:06:01.1Z      Running unittests src\lib.rs (target\debug\deps\victory_gpu-0123456789abcdef.exe)
test indirect::tests::a ... ok
test indirect::tests::b ... FAILED
test result: FAILED. 1 passed; 1 failed; 0 ignored; 0 measured; 0 filtered out
     Running unittests src/lib.rs (target/debug/deps/victory_hle-fedcba9876543210)
test modules::tests::b ... ok
test result: ok. 1 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out
"""


class TestRatchet(unittest.TestCase):
    def file(self, text):
        f = tempfile.NamedTemporaryFile("w", delete=False, suffix=".txt", encoding="utf-8")
        f.write(text)
        f.close()
        self.addCleanup(os.unlink, f.name)
        return f.name

    def run_with(self, log, known):
        return test_ratchet.main(["x", self.file(log), self.file(known)])

    def test_a_known_failure_passes(self):
        self.assertEqual(self.run_with(LOG, "victory_gpu::indirect::tests::b  # WARP\n"), 0)

    def test_a_new_failure_fails(self):
        self.assertEqual(self.run_with(LOG, "# none\n"), 1)

    def test_the_same_name_in_another_crate_is_another_test(self):
        log = LOG.replace("modules::tests::b ... ok", "indirect::tests::b ... FAILED")
        self.assertEqual(self.run_with(log, "victory_gpu::indirect::tests::b\n"), 1)

    def test_a_crate_that_does_not_build_fails(self):
        log = LOG + "error: could not compile `victory-gpu` (lib test) due to 2 previous errors\n"
        self.assertEqual(self.run_with(log, "victory_gpu::indirect::tests::b\n"), 1)

    def test_no_results_fails(self):
        self.assertEqual(self.run_with("error: the lock file needs to be updated\n", ""), 1)

    def test_colours_and_times_are_read_through(self):
        log = "\x1b[1m" + LOG.replace("test indirect::tests::b ... FAILED", "test indirect::tests::b ... \x1b[91mFAILED\x1b[0m")
        failed, _, passed, results = test_ratchet.read(self.file(log))
        self.assertEqual((passed, results), (2, 2))
        self.assertIn("victory_gpu::indirect::tests::b", failed)


if __name__ == "__main__":
    unittest.main()
