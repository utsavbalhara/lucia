//! lucia's switches: every change lucia takes into foxhound is read here, by
//! the name of its environment variable, from the one table [`SWITCHES`].
//!
//! - A variable set by itself wins, whatever else is set (`VICTORY_X=0` is
//!   off even in a group that turns it on).
//! - `VICTORY_LUCIA=off`: every lucia change is off, the on-by-default ones
//!   too, so what runs is foxhound 0.2.0-pre.4's code.
//! - `VICTORY_LUCIA=memory,cpu,gpu,fixes` (any of them, any case, comma
//!   separated): the switches of those groups take their group's value.
//! - Otherwise a switch has its default: off for everything that changes
//!   locking, timing or the picture, on only for pure additions.
//!
//! A switch that changes how shaders are translated is never in a group: the
//! launcher leaves `VICTORY_LUCIA` out of the stamp that decides whether the
//! title's shaders are translated again, so a group must not change one.

use std::str::FromStr;
use std::sync::OnceLock;

/// The groups `VICTORY_LUCIA` names.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Group {
    /// The card's memory: kept inside the budget, given back sooner.
    Memory,
    /// Work of the CPU, above all of the thread that submits.
    Cpu,
    /// Work of the card.
    Gpu,
    /// Corrections that can change the picture.
    Fixes,
}

impl Group {
    pub const ALL: [Group; 4] = [Group::Memory, Group::Cpu, Group::Gpu, Group::Fixes];

    pub fn name(self) -> &'static str {
        match self {
            Group::Memory => "memory",
            Group::Cpu => "cpu",
            Group::Gpu => "gpu",
            Group::Fixes => "fixes",
        }
    }

    fn parse(name: &str) -> Option<Group> {
        Group::ALL
            .into_iter()
            .find(|g| g.name().eq_ignore_ascii_case(name))
    }
}

/// One change's switch.
#[derive(Debug)]
pub struct Switch {
    /// Its environment variable.
    pub var: &'static str,
    /// The group that turns it on, and the value it then has.
    pub group: Option<(Group, &'static str)>,
    /// Its value when neither it nor its group is set (`None`: off).
    pub default: Option<&'static str>,
    /// Whether it changes how shaders are translated (then never in a group).
    pub shader: bool,
    /// What it does, for the start-up line.
    pub what: &'static str,
}

/// Every lucia switch.
pub const SWITCHES: &[Switch] = &[
    Switch {
        var: "VICTORY_MEMORY_CACHE_US",
        group: Some((Group::Cpu, "1000")),
        default: None,
        shader: false,
        what: "a reading of the card's memory this many microseconds old is given again instead of two more QueryVideoMemoryInfo calls (lucia)",
    },
    Switch {
        var: "VICTORY_CARD_ROOM_FOR_TARGETS_MB",
        group: Some((Group::Memory, "1536")),
        default: None,
        shader: false,
        what: "VRAM the texture queue leaves for render targets not made yet (pre.4's switch, 3072 when unset; froceurd-ai/foxhound bc79840be's 6 GB profile: 1536)",
    },
    Switch {
        var: "VICTORY_SLOT_EVICT",
        group: Some((Group::Memory, "1")),
        default: None,
        shader: false,
        what: "under VRAM pressure, idle host copies of textures go though title slots still show them, between two lines (85% and 75% of the budget, 256 MB a sweep) (trustno1-coder/VIctory-NVIDIA 64d4931, skornuta's memory stack)",
    },
    Switch {
        var: "VICTORY_BUDGET_PACK",
        group: Some((Group::Memory, "1")),
        default: None,
        shader: false,
        what: "host lists' 256-byte indirect budgets share 64 KiB buffers instead of one committed buffer each (trustno1-coder/VIctory-NVIDIA 64d4931, skornuta's memory stack)",
    },
    Switch {
        var: "VICTORY_ALLOCATOR_TRIM",
        group: Some((Group::Memory, "1")),
        default: None,
        shader: false,
        what: "command allocators taken anew at resets once VICTORY_ALLOCATOR_TRIM_S (30) seconds old, idle lists and spare scratch chunks freed: RAM back (trustno1-coder/VIctory-NVIDIA 64d4931, skornuta's memory stack)",
    },
    Switch {
        var: "VICTORY_RT_SKIN_SKIP",
        group: Some((Group::Gpu, "1")),
        default: None,
        shader: false,
        what: "the 30 CSComputeSkinning* passes, which only feed the ray-tracing structures, are left out while the structure builder is off (edsuuu/VI-BR-PORT ab4571df, 1556de82)",
    },
    Switch {
        var: "VICTORY_SHADER_FIXES",
        group: None,
        default: None,
        shader: true,
        what: "three small translator fixes (scalar load bounds, v_div_fixup NaN order, mask lane bits in wave64 halves) from trustno1-coder/VIctory-NVIDIA 0745a5d, feb90ad, c1d8179",
    },
    Switch {
        var: "VICTORY_PLACED_NO_FOLD",
        group: Some((Group::Fixes, "1")),
        default: None,
        shader: false,
        what: "a placed buffer view's first element is not folded into its address: clothing and caps no longer swap for single frames in cutscenes (trustno1-coder/VIctory-NVIDIA 64d4931)",
    },
    Switch {
        var: "VICTORY_UNDERWATER_WAVE32",
        group: None,
        default: None,
        shader: true,
        what: "the underwater transmission programs translate on 32-lane hosts again (black or missing water underwater; foxhound pull request #16 by JokerAttack)",
    },
    Switch {
        var: "VICTORY_TEARING",
        group: Some((Group::Cpu, "1")),
        default: None,
        shader: false,
        what: "frames shown as soon as presented (DXGI tearing / independent flip), not at the next refresh; a refused present falls back for the run (trustno1-coder/VIctory-NVIDIA 8fc2254)",
    },
    Switch {
        var: "VICTORY_WATER_LIGHT",
        group: None,
        default: None,
        shader: false,
        what: "0 leaves out the water's two tiled light programs (darker water, less card work); unset runs them, as pre.4 (after trustno1-coder/VIctory-NVIDIA 35c1560)",
    },
    Switch {
        var: "VICTORY_DUALSENSE",
        group: None,
        default: Some("auto"),
        shader: false,
        what: "PS5 pads (DualSense, Edge) read from HID over USB or Bluetooth in the slots XInput leaves free; 1 both, 0 off (trustno1-coder/VIctory-NVIDIA 025abd3)",
    },
    Switch {
        var: "VICTORY_SKIP_BINK",
        group: None,
        default: None,
        shader: false,
        what: "skip the title's Bink movies: 1 the ones that play once (logos, intro), all the looping ones too (trustno1-coder/VIctory-NVIDIA e31f474, after fxceless/victory-fork #613)",
    },
    Switch {
        var: "VICTORY_THREAD_TICKET",
        group: None,
        default: None,
        shader: true,
        what: "console threads from a group counter in compute groups of several host waves, as NVIDIA fills 2-D groups from 16x2 tiles (trustno1-coder/VIctory-NVIDIA 854f57f, TaynanGT/Vice-Tay c125c0c)",
    },
    Switch {
        var: "VICTORY_OWNERLESS_VIEWS",
        group: None,
        default: Some("1048576"),
        shader: false,
        what: "at most this many table entries of views no resource releases; the oldest go stale (trustno1-coder/VIctory-NVIDIA 89fd936): a backstop against the long-session RAM leak",
    },
    Switch {
        var: "VICTORY_DSP_CONVOLVE",
        group: None,
        default: Some("1"),
        shader: false,
        what: "the audio DSP's mono convolutions computed, so TVs, phone calls and reverb are heard (trustno1-coder/VIctory-NVIDIA eca45ac); VICTORY_DSP_GAIN scales them",
    },
    Switch {
        var: "VICTORY_RENDER_SCALE",
        group: None,
        default: None,
        shader: false,
        what: "the scene at this scale of the output (0.2 to 1) through the title's temporal renderer; Series S, no upscaler (froceurd-ai/foxhound bc79840be)",
    },
    Switch {
        var: "VICTORY_VRAM_HEADROOM_MB",
        group: Some((Group::Memory, "384")),
        default: None,
        shader: false,
        what: "no new texture block or speculative texture unless the card's use stays this far under its budget; idle copies go first past it (froceurd-ai/foxhound bc79840be)",
    },
    Switch {
        var: "VICTORY_TEXTURE_BLOCK_MB",
        group: Some((Group::Memory, "32")),
        default: None,
        shader: false,
        what: "texture blocks of 16 or 32 MiB instead of 64, so a small card gets more back after loading (froceurd-ai/foxhound bc79840be)",
    },
    Switch {
        var: "VICTORY_FRAME_TIMINGS_FILE",
        group: None,
        default: None,
        shader: false,
        what: "a CSV of every presented frame: interval, pipelines queued, VRAM budget and use (froceurd-ai/foxhound bc79840be)",
    },
    Switch {
        var: "VICTORY_LUCIA_PANEL",
        group: None,
        default: Some("1"),
        shader: false,
        what: "the F3 numbers panel in release builds too, hidden until F3 (trustno1-coder/VIctory-NVIDIA 35c1560)",
    },
    Switch {
        var: "VICTORY_FRAME_SPREAD",
        group: None,
        default: Some("1"),
        shader: false,
        what: "a log line of the frame times' spread: median, p95, p99, longest (trustno1-coder/VIctory-NVIDIA 9fed897)",
    },
    Switch {
        var: "VICTORY_POOL_STATS",
        group: None,
        default: None,
        shader: false,
        what: "what the texture pool's blocks hold, logged every 5 s (trustno1-coder/VIctory-NVIDIA ecfa1a6)",
    },
    Switch {
        var: "VICTORY_MEMORY_QUERIES",
        group: None,
        default: Some("1"),
        shader: false,
        what: "count of the card-memory queries (QueryVideoMemoryInfo) per frame in the frame line (lucia)",
    },
];

/// What `VICTORY_LUCIA` says.
#[derive(Debug, Default, PartialEq, Eq)]
pub struct Groups {
    pub off: bool,
    pub on: Vec<Group>,
    /// Names it gave that are no group.
    pub unknown: Vec<String>,
}

impl Groups {
    pub fn parse(value: Option<&str>) -> Groups {
        let mut groups = Groups::default();
        for name in value
            .unwrap_or("")
            .split(',')
            .map(str::trim)
            .filter(|n| !n.is_empty())
        {
            if name.eq_ignore_ascii_case("off") || name == "0" {
                groups.off = true;
            } else if let Some(g) = Group::parse(name) {
                if !groups.on.contains(&g) {
                    groups.on.push(g);
                }
            } else {
                groups.unknown.push(name.to_owned());
            }
        }
        if groups.off {
            groups.on.clear();
        }
        groups
    }
}

fn groups() -> &'static Groups {
    static GROUPS: OnceLock<Groups> = OnceLock::new();
    GROUPS.get_or_init(|| Groups::parse(std::env::var("VICTORY_LUCIA").ok().as_deref()))
}

/// `switch`'s value given what it was set to by itself (`explicit`) and
/// `VICTORY_LUCIA` (`groups`). `None`: off.
pub fn decide(switch: &Switch, explicit: Option<&str>, groups: &Groups) -> Option<String> {
    if let Some(v) = explicit {
        return Some(v.to_owned());
    }
    if groups.off {
        return None;
    }
    if let Some((group, value)) = switch.group
        && groups.on.contains(&group)
    {
        return Some(value.to_owned());
    }
    switch.default.map(str::to_owned)
}

/// The table's entry for `var`.
pub fn switch(var: &str) -> Option<&'static Switch> {
    SWITCHES.iter().find(|s| s.var == var)
}

/// The value of the lucia switch `var` (`None`: off). A name not in
/// [`SWITCHES`] is read from the environment alone (and fails tests).
pub fn get(var: &str) -> Option<String> {
    let explicit = std::env::var(var).ok();
    match switch(var) {
        Some(s) => decide(s, explicit.as_deref(), groups()),
        None => {
            debug_assert!(false, "{var} is not in victory_lucia::SWITCHES");
            explicit
        }
    }
}

/// Whether the lucia switch `var` is on (set, and not to `0`).
pub fn on(var: &str) -> bool {
    get(var).is_some_and(|v| v.trim() != "0")
}

/// The lucia switch `var` as a number, if it is on and parses.
pub fn number<T: FromStr>(var: &str) -> Option<T> {
    get(var).and_then(|v| v.trim().parse().ok())
}

/// Whether `VICTORY_LUCIA=off`.
pub fn all_off() -> bool {
    groups().off
}

/// Lines for the log at start: what `VICTORY_LUCIA` said, and every lucia
/// switch that is on with its value and why.
pub fn summary() -> Vec<String> {
    summary_with(groups(), |var| std::env::var(var).ok())
}

pub fn summary_with(groups: &Groups, env: impl Fn(&str) -> Option<String>) -> Vec<String> {
    let names: Vec<&str> = groups.on.iter().map(|g| g.name()).collect();
    let mut lines = vec![format!(
        "lucia: VICTORY_LUCIA {}{}",
        if groups.off {
            "off (every lucia change off)".to_owned()
        } else {
            format!("groups [{}]", names.join(","))
        },
        if groups.unknown.is_empty() {
            String::new()
        } else {
            format!("; not groups: {}", groups.unknown.join(","))
        }
    )];
    for s in SWITCHES {
        let explicit = env(s.var);
        if let Some(v) = decide(s, explicit.as_deref(), groups) {
            let why = if explicit.is_some() {
                "set".to_owned()
            } else if let Some((g, _)) = s.group.filter(|(g, _)| groups.on.contains(g)) {
                format!("group {}", g.name())
            } else {
                "default".to_owned()
            };
            lines.push(format!("lucia: {}={v} ({why}): {}", s.var, s.what));
        }
    }
    lines
}

#[cfg(test)]
mod tests {
    use super::*;

    const S: Switch = Switch {
        var: "VICTORY_T",
        group: Some((Group::Memory, "384")),
        default: None,
        shader: false,
        what: "t",
    };
    const D: Switch = Switch {
        var: "VICTORY_D",
        group: None,
        default: Some("1"),
        shader: false,
        what: "d",
    };

    #[test]
    fn groups_parse() {
        assert_eq!(Groups::parse(None), Groups::default());
        assert_eq!(Groups::parse(Some("")), Groups::default());
        let g = Groups::parse(Some(" Memory, gpu ,GPU"));
        assert_eq!(g.on, vec![Group::Memory, Group::Gpu]);
        assert!(!g.off);
        let g = Groups::parse(Some("memory,off"));
        assert!(g.off && g.on.is_empty());
        assert!(Groups::parse(Some("0")).off);
        assert_eq!(
            Groups::parse(Some("mem,cpu")).unknown,
            vec!["mem".to_owned()]
        );
    }

    #[test]
    fn a_variable_set_by_itself_wins() {
        let off = Groups::parse(Some("off"));
        let memory = Groups::parse(Some("memory"));
        assert_eq!(decide(&S, Some("0"), &memory).as_deref(), Some("0"));
        assert_eq!(decide(&S, Some("512"), &off).as_deref(), Some("512"));
        assert_eq!(
            decide(&D, Some("0"), &Groups::default()).as_deref(),
            Some("0")
        );
    }

    #[test]
    fn off_turns_off_the_defaults_too() {
        let off = Groups::parse(Some("off"));
        assert_eq!(decide(&D, None, &off), None);
        assert_eq!(decide(&S, None, &off), None);
    }

    #[test]
    fn a_group_gives_its_value_and_only_its_own() {
        assert_eq!(
            decide(&S, None, &Groups::parse(Some("memory"))).as_deref(),
            Some("384")
        );
        assert_eq!(decide(&S, None, &Groups::parse(Some("cpu,gpu"))), None);
        assert_eq!(decide(&S, None, &Groups::default()), None);
        assert_eq!(
            decide(&D, None, &Groups::parse(Some("cpu"))).as_deref(),
            Some("1")
        );
    }

    #[test]
    fn the_table_is_consistent() {
        for (i, s) in SWITCHES.iter().enumerate() {
            assert!(s.var.starts_with("VICTORY_"), "{}", s.var);
            assert!(
                SWITCHES[..i].iter().all(|t| t.var != s.var),
                "{} twice",
                s.var
            );
            assert!(
                !(s.shader && s.group.is_some()),
                "{}: a shader switch in a group would leave the launcher's translation stale",
                s.var
            );
            assert!(
                s.group
                    .is_none_or(|(_, v)| !v.trim().is_empty() && v.trim() != "0"),
                "{}: a group that turns it off",
                s.var
            );
            assert!(!s.what.is_empty(), "{}", s.var);
            assert_ne!(s.var, "VICTORY_LUCIA");
        }
    }

    /// The launcher and play-foxhound.ps1 leave every lucia switch that does
    /// not change a translation (and VICTORY_LUCIA) out of the stamp that
    /// decides whether the title's shaders are translated again, and keep
    /// every shader switch in it.
    #[test]
    fn the_launchers_stamps_leave_out_exactly_the_run_time_switches() {
        let launcher = include_str!("../../../launcher/Launcher.cs");
        let start = launcher
            .find("NotOfShaders = {")
            .expect("the launcher's NotOfShaders");
        let launcher = &launcher[start..start + launcher[start..].find("};").unwrap()];
        let script = include_str!("../../../scripts/play-foxhound.ps1");
        let start = script
            .find("$notOfShaders = @(")
            .expect("play-foxhound.ps1's list");
        let script = &script[start..start + script[start..].find(')').unwrap()];
        for list in [launcher, script] {
            assert!(
                list.contains("\"VICTORY_LUCIA\"") || list.contains("'VICTORY_LUCIA'"),
                "VICTORY_LUCIA"
            );
            for s in SWITCHES {
                let there = list.contains(&format!("\"{}\"", s.var))
                    || list.contains(&format!("'{}'", s.var));
                let why = if s.shader {
                    "a shader switch must stay in the stamp"
                } else {
                    "missing from a launcher's list"
                };
                assert_eq!(there, !s.shader, "{}: {why}", s.var);
            }
        }
    }

    #[test]
    fn the_summary_says_why() {
        let env = |v: &str| (v == "VICTORY_POOL_STATS").then(|| "1".to_owned());
        let lines = summary_with(&Groups::default(), env);
        assert!(lines[0].contains("groups []"), "{lines:?}");
        assert!(
            lines
                .iter()
                .any(|l| l.starts_with("lucia: VICTORY_POOL_STATS=1 (set)")),
            "{lines:?}"
        );
        assert!(
            lines
                .iter()
                .any(|l| l.starts_with("lucia: VICTORY_LUCIA_PANEL=1 (default)")),
            "{lines:?}"
        );
        let off = summary_with(&Groups::parse(Some("off")), |_| None);
        assert_eq!(off.len(), 1, "{off:?}");
        assert!(off[0].contains("off"));
    }
}
