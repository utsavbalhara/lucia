#!/usr/bin/env python3
"""Clippy ratchet for lucia.

foxhound (pre.4 and pre.5) does not pass its own `cargo clippy -- -D warnings` on the
pinned toolchain (rustc 1.98.1: about 25 lints in each build). lucia leaves
foxhound's code as it is, so its CI fails only when a change ADDS a warning:
the count of each (file, lint) pair may not go up from the baseline.

    cargo clippy --workspace --all-targets --locked --keep-going \
        --message-format=json > clippy.json
    python ci/lucia/clippy_ratchet.py clippy.json ci/lucia/clippy-baseline-plain.json
    python ci/lucia/clippy_ratchet.py clippy.json BASELINE --update   # write it

A warning is counted once however many targets (lib, lib test) report it.
"""

import json
import sys
from collections import Counter


def warnings(path):
    """(file, lint) -> count, from cargo's JSON messages; None when cargo did
    not get to the end (it stopped before building: a lock file it may not
    change, a manifest it cannot read), which must not pass as "no warnings"."""
    seen = set()
    counts = Counter()
    finished = False
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            line = line.strip()
            if not line.startswith("{"):
                continue
            try:
                m = json.loads(line)
            except json.JSONDecodeError:
                continue
            if m.get("reason") == "build-finished":
                finished = True
                continue
            if m.get("reason") != "compiler-message":
                continue
            msg = m.get("message") or {}
            if msg.get("level") not in ("warning", "error"):
                continue
            code = (msg.get("code") or {}).get("code")
            spans = [s for s in msg.get("spans") or [] if s.get("is_primary")]
            if not spans:
                # A summary ("N warnings emitted") or a hard error without a place.
                if msg.get("level") == "error" and code is None and "could not compile" not in msg.get("message", ""):
                    counts[("<no file>", "error: " + msg.get("message", "")[:120])] += 1
                continue
            s = spans[0]
            name = s["file_name"].replace("\\", "/")
            key = (name, s["line_start"], s["column_start"], code or msg.get("message", "")[:80])
            if key in seen:
                continue
            seen.add(key)
            counts[(name, code or ("error: " + msg.get("message", "")[:80]))] += 1
    return counts if finished else None


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 2
    now = warnings(argv[1])
    if now is None:
        print(f"clippy ratchet: {argv[1]} has no build-finished message: cargo stopped before it built (see its log)")
        return 1
    baseline_path = argv[2]
    if "--update" in argv[3:]:
        rows = [{"file": f, "lint": l, "count": n} for (f, l), n in sorted(now.items())]
        with open(baseline_path, "w", encoding="utf-8") as out:
            json.dump(rows, out, indent=1)
            out.write("\n")
        print(f"wrote {baseline_path}: {sum(now.values())} warnings in {len(now)} (file, lint) pairs")
        return 0
    with open(baseline_path, encoding="utf-8") as f:
        base = Counter({(r["file"], r["lint"]): r["count"] for r in json.load(f)})
    worse = {k: (base.get(k, 0), n) for k, n in now.items() if n > base.get(k, 0)}
    better = {k: (n, now.get(k, 0)) for k, n in base.items() if now.get(k, 0) < n}
    print(f"clippy: {sum(now.values())} warnings now, {sum(base.values())} in the baseline")
    for (f, l), (b, n) in sorted(better.items()):
        print(f"  fewer: {f}: {l}: {b} -> {n}")
    for (f, l), (b, n) in sorted(worse.items()):
        print(f"  NEW:   {f}: {l}: {b} -> {n}")
    if worse:
        print("clippy ratchet: a change adds warnings (see NEW above)")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
