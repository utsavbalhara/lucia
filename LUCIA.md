# lucia

foxhound 0.2.0-pre.5 plus what foxhound does not have yet, taken from other
GPL-3.0 VIctory forks and a few of lucia's own, for a 6 GB laptop card (RTX 4050
Laptop, Series S profile). Nothing here has run on that laptop yet.

## Rules
- **foxhound decides.** Where foxhound covers a goal, even by another method,
  lucia drops its own version; it comes back only if the laptop shows his is
  not enough. foxhound's defaults stand: lucia's groups never turn on his
  switches (the test script tries them in runs of their own).
- **lucia follows each foxhound release.** It is rebased onto every new one.
  Only the latest is kept on GitHub: `main`, no older tags or branches.
- **Every change has a switch.** With `VICTORY_LUCIA=off`, every lucia change is
  off and the code that runs is foxhound's, plus the fixes listed under "No
  switch" below.
- **Off by default:** anything that changes locking, timing or the picture.
  **On by default:** pure additions (they say so below).
- **`VICTORY_LUCIA=<groups>`** turns whole groups on (`memory`, `cpu`, `gpu`,
  `fixes`), for example `VICTORY_LUCIA=memory,gpu`. A switch set on its own, for
  example `VICTORY_X=0`, wins over its group.
- **One commit per change,** with its author credited.

## CI
foxhound does not pass its own `clippy -- -D warnings` on rustc 1.98.1 (pre.5
adds one more warning than pre.4). lucia keeps foxhound's code as it is, and CI
fails only when a change adds a warning (`ci/lucia/clippy_ratchet.py`, baselines
in `ci/lucia/`), or a test fails that is not on `ci/lucia/known-failing-tests.txt`.

## Changes

Every number in a source's notes is that author's own, from one PC.

### Testing tools
| Change | Switch | Default | From |
|---|---|---|---|
| CSV of every presented frame, with VRAM budget and use | `VICTORY_FRAME_TIMINGS_FILE=<new file>` | off | froceurd-ai/foxhound bc79840be |
| Frame-time spread in the log (median, p95, p99, longest) | `VICTORY_FRAME_SPREAD` | on | trustno1-coder/VIctory-NVIDIA 9fed897 |
| F3 numbers panel in release builds (hidden until F3) | `VICTORY_LUCIA_PANEL` | on | trustno1-coder/VIctory-NVIDIA 35c1560 |
| Card-memory queries per frame in the log | `VICTORY_MEMORY_QUERIES` | on | lucia |
| Texture-pool stats every 5 s | `VICTORY_POOL_STATS` | off | trustno1-coder/VIctory-NVIDIA ecfa1a6 |

### Groups
| Change | Switch | Group | From |
|---|---|---|---|
| Command allocators taken anew; idle lists and spare chunks freed | `VICTORY_ALLOCATOR_TRIM` | memory | trustno1-coder/VIctory-NVIDIA 64d4931 (skornuta's memory stack) |
| Indirect budgets share 64 KiB buffers | `VICTORY_BUDGET_PACK` | memory | the same |
| Idle texture copies go under pressure though slots show them | `VICTORY_SLOT_EVICT` | memory | the same |
| Present without waiting for the refresh (tearing) | `VICTORY_TEARING` | cpu | trustno1-coder/VIctory-NVIDIA 8fc2254 |
| A card-memory reading up to 1 ms old given again | `VICTORY_MEMORY_CACHE_US` | cpu (1000) | lucia |
| A slow pipeline off the screen that timed out once no longer makes every later frame wait | `VICTORY_PIPELINE_WAIT_ONCE` | cpu | tiadiff/VIctory-NVIDIA-LowStutter 9693551ce |
| Ray-tracing-only skinning passes left out (builder off) | `VICTORY_RT_SKIN_SKIP` | gpu | edsuuu/VI-BR-PORT ab4571df, 1556de82 |
| Placed buffer views keep their first element (no clothing swaps) | `VICTORY_PLACED_NO_FOLD` | fixes | trustno1-coder/VIctory-NVIDIA 64d4931 |

All are off unless their group or the switch itself is set.

### Your choice (no group)
| Change | Switch | Default | From |
|---|---|---|---|
| Scene at a lower scale through the temporal renderer (Series S, no upscaler) | `VICTORY_RENDER_SCALE=0.2..1` | off | froceurd-ai/foxhound bc79840be |
| Leave out the water's tiled light | `VICTORY_WATER_LIGHT=0` | off | after trustno1-coder/VIctory-NVIDIA 35c1560 |
| Skip Bink movies (1: once-only, all: looping too) | `VICTORY_SKIP_BINK` | off | trustno1-coder/VIctory-NVIDIA e31f474 |
| Audio: TVs, phone calls, reverb (DSP convolutions) | `VICTORY_DSP_CONVOLVE` | on | trustno1-coder/VIctory-NVIDIA eca45ac |
| At most a million ownerless view entries (RAM-leak backstop) | `VICTORY_OWNERLESS_VIEWS` | on (1048576) | trustno1-coder/VIctory-NVIDIA 89fd936 |
| PS5 pads over HID | `VICTORY_DUALSENSE` | on (auto) | trustno1-coder/VIctory-NVIDIA 025abd3 |

### Shader switches
| Change | Switch | From |
|---|---|---|
| NVIDIA: 2-D group threads from a counter | `VICTORY_THREAD_TICKET=1` | trustno1-coder/VIctory-NVIDIA 854f57f |
| Three small translator fixes | `VICTORY_SHADER_FIXES=1` | trustno1-coder/VIctory-NVIDIA 0745a5d, feb90ad, c1d8179 |

Shader switches change translations, so they are never in a group. Setting
one translates the title's shaders again once.

### No switch
These only change cases that crashed, leaked, raced, wrapped or ignored an
error, or do the same work with fewer allocations, so `VICTORY_LUCIA=off` keeps
them. Each is its author's commit:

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
- No scratch allocations in `relay_merge`, `send::take` and `refresh_front` (tiadiff, e4d5707f0).

The first 16 are as taken from trustno1-coder/VIctory-NVIDIA. Because the
translator's source changed, any lucia build translates the title's shaders
again once, `VICTORY_LUCIA=off` or not.

### Dropped for foxhound pre.5's own
| lucia's (on pre.4) | foxhound pre.5's |
|---|---|
| The 6 GB gate: VRAM headroom, 16 or 32 MiB texture blocks, idle copies first (froceurd-ai/foxhound bc79840be) | A texture the card has no room for is made in the PC's memory (`VICTORY_TEXTURES_IN_PC`, on) |
| Room for render targets 1,536 MB in the memory group | 1,536 MB by default on Series S |
| Underwater transmission on NVIDIA (`VICTORY_UNDERWATER_WAVE32`, foxhound pull request #16) | Taken without a switch |
| Guards lock and journal in parts (VI-BR-PORT accf24b1b, 43afb5a27; never ported) | Write faults without the guards' lock (`VICTORY_FAULT_UNLOCKED=1`, off) |

### Not taken yet, and why
- **Compare every N submissions** (VI-BR-PORT bd9a382fa, b817ae6f5). It needs VI-BR-PORT's own compare-tracking (`host/heat.rs`, about 900 lines over five commits). Take it if the card's compares show up large.
- **Heap-slot walk on a worker** (KevinPratap/ApexVI 284975c13; its author marked it untested) and **CopiedPages** (TaynanGT/Vice-Tay db28bb874; 1,835 lines, no number). Only if the panel or frame line shows those costs.
- **Paired wave form** (VI-BR-PORT 1fa0ed100, 1,146 lines): console 64-lane waves on 32-lane host waves, per program. Only if the laptop shows effects missing on NVIDIA.
- **HeapRanges packed by bucket** (tiadiff a18910fba, 151 lines in `draw.rs`): after the laptop's first table.
- **Window present fix** (VIctory-NVIDIA 3f054e4): does not apply.

## Testing on the laptop
- **Downloads.** CI's "lucia builds" workflow makes two downloads per run: `lucia-windows-x64` and `foxhound-pre5-windows-x64` (untouched foxhound pre.5), both built the same way. Each has the launcher (`Foxhound.exe`) and `victory.exe`.
- **The test.** `lucia-ab.ps1`, in lucia's download, runs both builds with your launcher's own switches, a group at a time, and prints one table. Its header says how to run it.
- **The runs.** Untouched foxhound; lucia with `VICTORY_LUCIA=off`, with its defaults, and with each group; the shader switches; everything; and foxhound's own off-by-default switches on untouched foxhound (`fh-unlocked`: `VICTORY_FAULT_UNLOCKED=1`; `fh-framegen`: `VICTORY_FRAMEGEN=1`, which needs DLSS and the Streamline folder set in the launcher).
- **What run 2 means.** With `VICTORY_LUCIA=off`, lucia runs pre.5's code plus the "No switch" fixes. A gap between runs 1 and 2 points at those fixes.
- **Switches from the launcher.** The launcher's "Further switches" box takes any switch above, one `NAME=value` a line (`VICTORY_` is put in front). lucia's run-time switches do not make it translate the shaders again.
