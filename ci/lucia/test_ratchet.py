#!/usr/bin/env python3
"""Test ratchet for lucia.

foxhound 0.2.0-pre.4's own tests do not all pass on a GitHub Windows runner
(three of victory-gpu's, of 451, fail there before any lucia change: see
known-failing-tests.txt). lucia's CI fails when a test fails that is not on
that list, when a test binary does not build, or when cargo gives no test
results at all.

    cargo test --workspace --locked --no-fail-fast 2>&1 | tee tests.log
    python ci/lucia/test_ratchet.py tests.log ci/lucia/known-failing-tests.txt

A test is named by its crate's test binary and its path, as
`victory_gpu::indirect::tests::warp_batch_charges_every_execution`.
"""

import re
import sys

RUNNING = re.compile(r"Running (?:unittests )?\S+ \((?:.*[\\/])?deps[\\/]([A-Za-z0-9_]+)-[0-9a-f]+(?:\.exe)?\)")
FAILED = re.compile(r"^test (\S+) \.\.\. FAILED")
RESULT = re.compile(r"test result: (ok|FAILED)\. (\d+) passed; (\d+) failed")
COMPILE = re.compile(r"error: could not compile `([^`]+)`")
ANSI = re.compile(r"\x1b\[[0-9;]*m")


def read(log_path):
    """(failed test names, binaries that did not build, passed count, results seen)."""
    failed, unbuilt = set(), set()
    passed, results = 0, 0
    binary = "?"
    with open(log_path, encoding="utf-8", errors="replace") as f:
        for raw in f:
            line = ANSI.sub("", raw).strip()
            # GitHub's log puts a time in front of each line.
            line = re.sub(r"^\d{4}-\d\d-\d\dT[\d:.]+Z\s+", "", line)
            if m := RUNNING.search(line):
                binary = m.group(1)
            elif m := FAILED.match(line):
                failed.add(f"{binary}::{m.group(1)}")
            elif m := RESULT.search(line):
                results += 1
                passed += int(m.group(2))
            elif m := COMPILE.search(line):
                unbuilt.add(m.group(1))
    return failed, unbuilt, passed, results


def known(path):
    with open(path, encoding="utf-8") as f:
        return {l.split("#")[0].strip() for l in f if l.split("#")[0].strip()}


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 2
    failed, unbuilt, passed, results = read(argv[1])
    expected = known(argv[2])
    print(f"tests: {passed} passed, {len(failed)} failed in {results} test binaries; {len(expected)} known to fail")
    bad = False
    if results == 0:
        print("test ratchet: no test results in the log (cargo stopped before testing?)")
        bad = True
    for name in sorted(unbuilt):
        print(f"  DOES NOT BUILD: {name}")
        bad = True
    for name in sorted(failed - expected):
        print(f"  NEW FAILURE: {name}")
        bad = True
    for name in sorted(expected - failed):
        print(f"  passes now (was known to fail): {name}")
    for name in sorted(failed & expected):
        print(f"  known failure: {name}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
