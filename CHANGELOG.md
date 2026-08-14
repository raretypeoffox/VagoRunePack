# Changelog

All notable changes to VagoRunePack are documented here. The project uses semantic versioning with prerelease identifiers while live Rune/AVATAR validation is incomplete.

## [v0.1.0-beta.1] - 2026-08-13

### Added

- Initial public beta of the modular Rune-native AVATAR automation package.
- Normalized GMCP state and reload-safe named registrations.
- A single lag-aware scheduler for prioritized, deduplicated, cooldown-aware, sequential actions.
- Lazy-loaded policies for 27 classes, data-driven race behavior, combat, healing, rescue, targeting, buffs, physical stances, QI, Bladedancer rotations, and guarded recovery.
- Authenticated, allowlisted leader commands and MDAY-oriented isolated profiles.
- Transient inventory handling with conservative allegiance and junk hygiene.
- Compact status UI, class/race affect view, and opt-in filtered chat pane.
- Standalone 50-test suite, PowerShell profile helpers, contributor guidance, and public MDAY documentation.

### Validation status

- Standalone policy, normalization, registration, scheduler, security, and isolation coverage is included.
- Live Rune 0.8.0 and AVATAR validation remains outstanding for the items marked in progress in PORTING.md.

[v0.1.0-beta.1]: https://github.com/raretypeoffox/VagoRunePack/releases/tag/v0.1.0-beta.1
