# Artemis parity matrix

Status values are `deferred`, `in progress`, `verified`, or `intentionally omitted`. Verified means covered by the standalone suite; live AVATAR acceptance still requires Rune `/test` and gameplay validation. See `GAMELOOP.md` for the detailed GameLoop source map and intentional Rune deviations.

| Area | Status | Notes |
|---|---|---|
| Modular Rune bootstrap and namespace | verified | One shared entry point; named registrations are reload-safe. |
| Configuration and isolated profiles | verified | Defaults, durable preferences, profile overrides, launch scripts. |
| Normalized character/vitals/room state | verified | String-number and partial-payload coverage. |
| Class/race profile defaults | verified | Artemis level-aware spells, healing, skills, kill styles, surge, frenzy, and Troll revival defaults. |
| Affects lookup and duration parsing | verified | Core, class, stance, exhaustion, racial, and debuff vocabulary. |
| Group normalization and summaries | verified | Leader, positions, HP percentages, injury counts, healer exclusions, and an Artemis-style five-second `Char.Group.List` refresh. |
| Lag-aware action scheduler | verified | Priority, dedupe, cooldown, one in-flight action, sequential steps. |
| Minimal status UI | in progress | Rune-native bar complete; live width/style validation pending. |
| Class/race affect status | in progress | `/affects` provides aligned 1-3 column core, class, race, cooldown, debuff, and catalogued-active sections without shadowing AVATAR's `affects`; formatter and selection rules are unit-tested, live Rune colors pending. |
| Optional chat pane | in progress | Disabled state has no runtime registrations; compact/half-screen sizing, F1-F5 filters, INFO isolation, and teardown are unit-tested. Live Rune layout/key validation remains. |
| Auto-login and reconnect | in progress | Per-profile/shared-password precedence, missing-password safety, whitespace-tolerant login prompt matching, and named Ctrl+R reconnect are unit-tested; live prompt and binding validation remain. |
| Authenticated leader commands | verified | Current GMCP leader plus Artemis phrase/pattern allowlist, including comfort/wall/longshot, Rogue pick, planar send, revival/Frenzy coordination, `dropjunk`, recovery support, sleeping/color portal entry, and missing-follower reports; no arbitrary execution. |
| PreachUp | verified | Priest seven-spell preach sequence plus class/race-aware follower spell-up, configurable bots/preferences, personal MDAY actions, cleanup, monitor selection, and sleep behavior. |
| Portal and plane following | in progress | Departure-correlated leader plane following, Thorngate duo handling, Foci/HP delay gates, concentration retry, and the Artemis two-south traversal loop are unit-tested; live captures remain. |
| Beckon and follow continuity | in progress | GMCP-leader-authenticated beckon, stand/follow sequencing, failure reports, and room/group missing comparison are unit-tested; live line validation pending. |
| Combat lifecycle | in progress | Immediate Artemis priority text starts (condition, battle cry, and own attacks), Solitude-gated authenticated groupmate strikes, authoritative text endings, and GMCP reconciliation; live line validation pending. |
| Failure feedback and cooldown locks | verified | Fizzle, mana, unavailable action, sleeping, planeshift/concentration retry, not-learned/shadow-scoped command locks, and room-scoped spell suppression. |
| Post-combat buff manager | in progress | Sequential, exhaustion-aware sanctuary/configured buffs, Artemis class maintenance (including Paladin Prayer/Holy Zeal, Priest Intervention, Wizard Ether Link/Warp, and configured Pantheon/high-magick/kinetic/stratum choices), Frenzy/Fervor gates, full-recovery wake, and warning-only alignment handling are unit-tested; live spell feedback remains. |
| Undocumented compatibility aliases | in progress | Selection, manual flash, MDAY-only authenticated x/flash requests, missing, speedwalk, roomindiv, max-veil, and inspire paths are scheduler- and guard-tested; `kf`, `kff`, and `setup` remain explicitly deferred. |
| Targeting | verified | Numeric NPC selection, charmed/exclusion gates, safe-area suppression. |
| AutoKill and killstyle | verified | Authenticated leader emote, combat/autotarget gates, class defaults, and pounce/shadowcast fallbacks. |
| Healing | verified | Artemis Lord/Hero thresholds and mana reserves, randomized follower staggering, lowest/fixed targets, exclusions, augment, Priest preaching, Netherworld handling, and low-mana warning. |
| Rescue | verified | Artemis-style `ar` list management, auto/all/small selection, monitor rescue, safety gates, cooldowns, and shared event-driven Paladin/Fury special-rescue attacker tracking under the master autorescue toggle. |
| Mage/caster policy | verified | Single/AOE selection, unsafe-room/mob gates, mob-death swaps, surge limits and mana adjustment, active quicken lag, Psi stomp protection, Sorcerer exhaustion/thunderhead, Wizard ether crash, and Stormlord thunderhead sequencing. |
| Priest/healer policy | verified | Artemis cast-before-heal priority, tiered healing, Priest preaching/caster fallback, reactive Clarify/Panacea, Solitude requests, and Intervention maintenance. |
| Warrior/physical policy | in progress | Rescue-aware Protective/Surefoot selection and Soldier Echelon/Square fallback are unit-tested; live stance exhaustion validation remains. |
| Monk/Shadowfist QI policy | in progress | Artemis Hero/Lord stance selection, sequential outer/inner QI, chakra capture/ambiguity handling, rescue suppression, and event-driven chakra probes are unit-tested; live text/GMCP validation remains. |
| Explicit per-class modules | in progress | All 27 supported classes lazy-load their own positive/negative action gates. Vizier blood pools/Soul Shackle/Final Rites/stance safety, Priest reactions, Bodyguard Focus Fire, Ripper Tear, BCI quickcast, class maintenance, adaptive physical stances, QI, ammo/reload, dance, rally, and kinetic resource gates are unit-tested; live validation remains. |
| GameLoop - Bladedancer | in progress | All Artemis dance patterns, duration thresholds, exhaustion-aware restart/target gates, manual next-dance override, low-mana trance break, bounded enter/deepen sequencing, depth triggers, and aliases are unit-tested; live dance text/GMCP validation remains. |
| Ammunition and sequential AutoFletch | in progress | Archer/Assassin/Fusilier gates, named result/failure triggers, corpse/ground pickup, reload/Focus Fire, event-driven low-mana resume, and one-command scheduler sequencing are unit-tested; live Rune line validation remains. |
| Hero Stormlord spell selection | verified | Uses `disintegrate` only; Artemis's invalid `acid rain` AOE default is intentionally corrected. |
| Race policies | in progress | Combat-gated Troll revival and exact UP/DOWN/available announcements plus Firedrake/Dragon breath, Kzinti/Half-Orc/Orc frenzy, Ignatur fire aura, Illithid mindflay, Drider imbue, Giant, and Gargoyle are unit-tested; live validation pending. |
| Transient GMCP inventory | in progress | `Char.Items.Inv` snapshots plus List/Add/Remove normalization and duplicate quantities are unit-tested; state is never persisted. Live AVATAR payload validation pending. |
| Junk whitelist | verified | All 256 active Artemis rows (249 unique names) are imported; both commented exclusions remain protected. |
| Allegiance classification | verified | Item names and keyword exceptions only; allegiance takes precedence over junk. Clues, planes, progress, and reports remain omitted. |
| Automatic loot hygiene | in progress | Default-on autojunk/autoalleg, paced no-lag actions, combat/sleep pause, bag failure retention, snapshot cleanup, and local/leader `dropjunk` are unit-tested; live bag messages pending. |
| Sanctuary and debuff recovery | in progress | Artemis sanctuary class/level rules, excluded rooms, Priest verification, MDAY warnings, blindness/poison/curse/flight recovery, and stand-first retry are unit-tested; live trigger captures pending. |
| Guarded death recovery | in progress | Exact Hero cloud route, guarded configured routes, room-change verification, proportional heal requests, recovery diagnostics, and corpse-help cancellation are unit-tested. No unguarded Lord route is shipped. |
| Opt-in group support | in progress | Gurney, salvation, soul cleanse, threnody, remove curse, poison help, action tracing, and leader ordering include class/room/group/lag guards; all remain disabled by default pending live validation. |
| Full inventory/reporting database | intentionally omitted | Inventory List, AltList, lockers, insignia, cross-character reports, and persistent item records remain outside Rune core. |
| Mapper | deferred | Outside current scope. |
| Rich Mudlet GUI | intentionally omitted | Replaced by compact Rune status UI. |
| Run statistics and cosmetic triggers | deferred | Add only after gameplay parity and profiling. |
| Cross-process IPC | deferred | MDAY coordination currently uses authenticated in-game group tells. |
| 1/10/50-client benchmarks | in progress | A 50-profile structural fixture verifies deep isolation, eight exact GMCP handlers, no inventory timer/persistence, and one repeating timer. Rune process/CPU/network benchmarks remain pending. |
