# GameLoop implementation notes

This document records the durable decisions behind the Artemis GameLoop port. Use
`PORTING.md` for the broader feature matrix and live-validation status.

## Behavioral references

The primary Artemis references are:

- `ScriptPackage/Vagonuth Additional Packages/GameLoop/GameLoop.lua`
- `ScriptPackage/Vagonuth Additional Packages/GameLoop/GameLoop - BLD.lua`
- `ScriptPackage/Vagonuth Additional Packages/Pantheon Spells.lua`
- `ScriptPackage/Vagonuth Additional Packages/PSI Scripts/Psi Kinetic Enhancers.lua`
- `ScriptPackage/Vagonuth Additional Packages/Combat Scripts/High Magicks Auras.lua`
- `TriggerPackage/Vagouth Package/Chakra Look.lua`

Artemis is the behavioral reference, not the architecture to reproduce.

## Rune module map

| Concern | Rune implementation |
|---|---|
| Five-second housekeeping and group refresh | `vago/automation/game_loop.lua` |
| Combat priority and active class dispatch | `vago/automation/combat.lua` |
| Out-of-combat class buffs (including Prayer, Holy Zeal, Intervention, and Wizard Ether), Frenzy/Fervor, wake, and alignment warning | `vago/automation/maintenance.lua` |
| Warrior/Soldier stance and Monk/Shadowfist QI behavior | `vago/automation/physical.lua` |
| Bladedancer dance patterns and bladetrance | `vago/automation/bladedancer.lua` and `vago/data/bladedancer.lua` |
| Event-driven class combat/support and authenticated group services | `vago/automation/class_features.lua` and `vago/automation/group_features.lua` |
| Class loading and wrappers | `vago/automation/classes/*.lua` |
| Race combat behavior | `vago/automation/races.lua` |
| Affect/exhaustion normalization | `vago/data/affects.lua` |
| Class/race terminal affect panel | `vago/data/affect_status.lua` and `vago/ui/affect_status.lua` |

## Required invariants

- Keep GameLoop decisions event-driven. The existing five-second housekeeping loop
  is the only repeating automation timer.
- Submit every game command through `Vago.actions`. Multi-command behavior must use
  scheduler sequences; never introduce semicolon stacks.
- Preserve rescue, critical healing, recovery, class-action, ordinary attack, buff,
  and loot priority ordering.
- Class modules remain lazy-loaded. Shared physical helpers may be loaded centrally,
  but inactive class policies must not run.
- Ordinary automation remains suppressed while disconnected, dead, recovering,
  sleeping, resting, or safe. The full-recovery `stand` action is a narrow,
  explicit exception and must remain fully guarded.
- Chakra probes are driven by `Room.Players`, not polling. Conflicting chakra
  reports for identically named mobs must disable chakra targeting until reset.
- A configured legacy stance must not override adaptive Warrior, Bodyguard, Ripper,
  Paladin, Soldier, Monk, or Shadowfist policy.

## Intentional differences from Artemis

- Rune uses normalized GMCP state and named callbacks instead of Mudlet globals and
  file-per-trigger state.
- Class maintenance is controlled by `autobuff`; physical/QI behavior is controlled
  by `autostance`. Artemis sometimes couples unrelated out-of-combat buffs to
  AutoStance.
- Alignment below the configured threshold produces a throttled local warning.
  Rune never casts or preaches absolve automatically.
- Level-gear switching and arbitrary `CustomGameLoop` execution are not ported.
- Rune serializes outer- and inner-QI actions through the scheduler instead of
  issuing both commands in one Mudlet loop.
- Unknown affects, stances, chakra values, and class resources fail closed.

## Configuration

- `automation.autobuff`: class maintenance and configured buffs.
- `automation.autofrenzy`: eligible Frenzy; Paladin Fervor follows oath rules
  independently.
- `automation.autostance`: adaptive physical stances, QI, and Bladedancer patterns.
- `maintenance.wake_when_recovered`: guarded full-regeneration wake behavior.
- `maintenance.alignment_warning`, `alignment_threshold`, and
  `warning_cooldown`: warning-only alignment handling.
- `maintenance.high_magick_spell`: selected Lord Mage high magick.
- `preachup.cleric_spell`: selected Cleric Pantheon spell.
- `preachup.kinetic_enhancers`: ordered Psi enhancer choices.
- `preachup.stratums`: one or two ordered Stormlord stratum names, or `off`.
  Legacy `preachup.stratum_commands` remains accepted as input.
- `preachup.prayer`: Paladin Prayer deity selected by the `prayer` alias.
- `class.rogue`: authenticated pick-sequence container, item, armor threshold,
  low-armor restoration item/container, and hand preference.
- `class.monk` and `class.shadowfist`: QI thresholds and enable flags.
- `class.bladedancer`: dance pattern and bladetrance mana thresholds.

## Verification boundary

The standalone suite covers action/no-action gates, sequencing, exhaustion,
authentication, state isolation, and the one-timer invariant. Before marking the
corresponding `PORTING.md` rows verified in production, validate:

- exact AVATAR affect and exhaustion names;
- chakra probe room descriptions and both chakra response lines;
- stance and fang failure/exhaustion feedback;
- live GMCP timing after sequential outer/inner QI;
- class-buff success/failure feedback and reconnect restoration;
- `/reload` callback replacement and Rune `/test` trigger captures.
