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

Every number in a source's notes is that author's own, from one PC.

### Testing tools (batch 0)
| Change | Switch | Default | From |
|---|---|---|---|
| CSV of every presented frame, with VRAM budget and use | `VICTORY_FRAME_TIMINGS_FILE=<new file>` | off | froceurd-ai/foxhound bc79840be |
| Frame-time spread in the log (median, p95, p99, longest) | `VICTORY_FRAME_SPREAD` | on | trustno1-coder/VIctory-NVIDIA 9fed897 |
| F3 numbers panel in release builds (hidden until F3) | `VICTORY_LUCIA_PANEL` | on | trustno1-coder/VIctory-NVIDIA 35c1560 |
| Card-memory queries per frame in the log | `VICTORY_MEMORY_QUERIES` | on | lucia |
| Texture-pool stats every 5 s | `VICTORY_POOL_STATS` | off | trustno1-coder/VIctory-NVIDIA ecfa1a6 |

### Changes (batch 1)
| Change | Switch | Default | Group | From |
|---|---|---|---|---|
| VRAM headroom: no new texture block or speculative texture past budget less headroom; idle copies go first | `VICTORY_VRAM_HEADROOM_MB` | off | memory (384) | froceurd-ai/foxhound bc79840be |
| Texture blocks of 16 or 32 MiB | `VICTORY_TEXTURE_BLOCK_MB` | off (64) | memory (32) | froceurd-ai/foxhound bc79840be |
| Present without waiting for the refresh (tearing) | `VICTORY_TEARING` | off | cpu | trustno1-coder/VIctory-NVIDIA 8fc2254 |
| Placed buffer views keep their first element (no clothing swaps) | `VICTORY_PLACED_NO_FOLD` | off | fixes | trustno1-coder/VIctory-NVIDIA 64d4931 |
| Scene at a lower scale through the temporal renderer (Series S, no upscaler) | `VICTORY_RENDER_SCALE=0.2..1` | off | none | froceurd-ai/foxhound bc79840be |
| Leave out the water's tiled light | `VICTORY_WATER_LIGHT=0` | off | none | after trustno1-coder/VIctory-NVIDIA 35c1560 |
| Audio: TVs, phone calls, reverb (DSP convolutions) | `VICTORY_DSP_CONVOLVE` | on | none | trustno1-coder/VIctory-NVIDIA eca45ac |
| At most a million ownerless view entries (RAM-leak backstop) | `VICTORY_OWNERLESS_VIEWS` | on (1048576) | none | trustno1-coder/VIctory-NVIDIA 89fd936 |
| PS5 pads over HID | `VICTORY_DUALSENSE` | on (auto) | none | trustno1-coder/VIctory-NVIDIA 025abd3 |
| Skip Bink movies (1: once-only, all: looping too) | `VICTORY_SKIP_BINK` | off | none | trustno1-coder/VIctory-NVIDIA e31f474 |
| NVIDIA: 2-D group threads from a counter | `VICTORY_THREAD_TICKET=1` | off | shader switch | trustno1-coder/VIctory-NVIDIA 854f57f |
| Underwater transmission translates on NVIDIA | `VICTORY_UNDERWATER_WAVE32=1` | off | shader switch | foxhound pull request #16 |
| Three small translator fixes | `VICTORY_SHADER_FIXES=1` | off | shader switch | trustno1-coder/VIctory-NVIDIA 0745a5d, feb90ad, c1d8179 |

Shader switches change translations, so they are never in a group. Setting
one translates the title's shaders again once.

### Fixes without a switch
These only change cases that crashed, leaked, raced, wrapped or ignored an
error, so `VICTORY_LUCIA=off` keeps them. Each is its author's commit, as
taken from trustno1-coder/VIctory-NVIDIA:

- Descriptor slots of split submissions given back (cccw, #1320).
- The texture a placed view aliases is pinned while copied (CuteBooty).
- Timestamp slots are fenced before reuse (krofty).
- XMem page numbers reused before they pass the title's 21 bits (illuminatedfellow).
- A view moved to a tiled level keeps its minimum LOD (fxceless).
- A panicking pipeline build is refused and its worker carries on (fxceless).
- Multisampled block-compressed layouts refused (Damokles2).
- Console texture formats 189-191 (uiliannn).
- A save version that cannot be removed no longer fails its container (fxceless).
- GetModuleFileName clears the last error (Maraco91).
- `pending_with` completes its own call (Diego Casares).
- The loader no longer overflows on RVAs past 4 GiB (Diego Casares).
- Fence waits report failures (DexNom).
- A parallel compare's first cut no longer wraps (Sinan Mutlu).
- The up-copy check forgets copies that are gone (DiosET3RN0).
- An out-of-range scalar code is a translation error, not a panic (illuminatedfellow).

Because the translator's source changed, any lucia build translates the
title's shaders again once, `VICTORY_LUCIA=off` or not.

## Testing on the laptop
- **Downloads.** CI's "lucia builds" workflow makes two downloads per run: `lucia-windows-x64` and `foxhound-pre4-windows-x64`, both built the same way. Each has the launcher (`Foxhound.exe`) and `victory.exe`.
- **The test.** `lucia-ab.ps1`, in lucia's download, runs both builds with your launcher's own switches, a group at a time, and prints one table. Its header says how to run it.
- **The groups.** `VICTORY_LUCIA=memory`, `cpu`, `gpu` and `fixes`. Shader switches get a run of their own.
- **What run 2 means.** With `VICTORY_LUCIA=off`, lucia runs pre.4's code plus the fixes without a switch listed above. A gap between runs 1 and 2 points at those fixes.
- **Switches from the launcher.** The launcher's "Further switches" box takes any switch above. lucia's run-time switches do not make it translate the shaders again.
