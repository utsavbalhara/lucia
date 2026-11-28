# lucia

foxhound 0.2.0-pre.4 with changes taken from other GPL-3.0 VIctory forks, plus a
few of its own, for a 6 GB laptop card (RTX 4050 Laptop, Series S profile).
Nothing here has run on that laptop yet.

## Rules
- **Every change has a switch.** With `VICTORY_LUCIA=off`, every lucia change is
  off and the code that runs is foxhound pre.4's.
- **Off by default:** anything that changes locking, timing or the picture.
  **On by default:** pure additions (they say so below).
- **`VICTORY_LUCIA=<groups>`** turns whole groups on (`memory`, `cpu`, `gpu`,
  `fixes`), for example `VICTORY_LUCIA=memory,gpu`. A switch set on its own, for
  example `VICTORY_X=0`, wins over its group.
- **One commit per change,** with its author credited.

## CI
foxhound pre.4 does not pass its own `clippy -- -D warnings` on rustc 1.98.1.
lucia keeps foxhound's code as it is, and CI fails only when a change adds a
warning (`ci/lucia/clippy_ratchet.py`, baselines in `ci/lucia/`).

## Changes

| Change | Switch | Default | Group | From |
|---|---|---|---|---|
