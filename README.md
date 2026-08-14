# VagoRunePack

> **Early beta — use with care.** VagoRunePack has extensive standalone test coverage, but many triggers, GMCP payloads, class policies, and UI details still need live validation in Rune and AVATAR. Start with a non-critical follower and keep automation supervised.

**Lightweight, fast, Rune-native AVATAR automation—especially for isolated MDAY followers.**

VagoRunePack brings familiar Artemis/Vago-style commands to [Rune](https://runemud.com) without Mudlet globals, polling-heavy loops, or a large GUI. Each character can run in its own Rune process while sharing one modular package and one lag-aware action scheduler.

Already using Mudlet? Use [VagoPack](https://github.com/raretypeoffox/vagonuth-package) instead.

[Download the current beta from GitHub Releases](https://github.com/raretypeoffox/VagoRunePack/releases)

![VagoRunePack command overview](docs/images/VagoRunePack-AllTheCmdsYouKnowAndLove.png)

*Familiar automation commands and compact diagnostics in Rune.*

![VagoRunePack chat dropdown window](docs/images/VagoRunePack-ChatDropDownWindow.png)

*The optional filterable chat pane; disabled followers do no chat-specific processing.*

## What is included

- Normalized GMCP state for character, vitals, room, group, affects, and transient inventory data.
- One lag-aware action queue with priorities, deduplication, cooldowns, sequential steps, and a single command in flight.
- Lazy-loaded policies for 27 AVATAR classes plus class- and race-aware combat, healing, rescue, buffs, stances, QI, and Bladedancer behavior.
- Authenticated group-leader requests: the speaker must match the current GMCP leader and the command must be allowlisted.
- Artemis-style PreachUp, targeting, surge, recovery, sequential fletching, and default-on allegiance/junk hygiene.
- A compact status bar, /affects panel, and opt-in chat pane.
- Reload-safe named Rune registrations and event-driven decisions. The five-second housekeeping task is the only repeating automation timer.
- Isolated per-character profiles and PowerShell helpers designed for MDAY follower fleets.

See [PORTING.md](PORTING.md) for the exact parity matrix and [GAMELOOP.md](GAMELOOP.md) for behavioral and architectural decisions.

## Requirements

- [Rune](https://runemud.com), targeting version **0.8.0**. Follow the official [Rune installation guide](https://runemud.com/getting-started/installation/).
- An AVATAR MUD character with GMCP enabled.
- Windows PowerShell or PowerShell 7 for the included profile helpers. The package itself is Lua and runs inside Rune.
- Lua 5.4 or a compatible Lua interpreter only if you want to run the standalone tests.

VagoRunePack is not a Mudlet package and does not require Mudlet.

## Installation

Clone the repository, or download and extract a beta from [GitHub Releases](https://github.com/raretypeoffox/VagoRunePack/releases):

    git clone https://github.com/raretypeoffox/VagoRunePack.git
    cd VagoRunePack

Create an isolated profile and start it:

    .\tools\Set-SharedPassword.ps1 -Password (Read-Host -AsSecureString)
    .\tools\New-Profile.ps1 -Name Mychar
    .\tools\Start-Profile.ps1 -Name Mychar

The default connection is avatar.outland.org:3000. Override -RunePath, -ServerHost, or -Port when needed. The password helper avoids putting the password in PowerShell history, but the resulting profiles/password.txt is plaintext at rest; protect the directory. You may omit the shared password and set a per-profile password instead.

For manual setup on another platform, copy profiles/_template to a private directory, replace the placeholders in profile.lua, and start Rune with that directory as --config-dir. Never commit the resulting profile or store.

## Profile configuration

Edit profiles/&lt;character&gt;/profile.lua. The generated file contains safe examples; its overrides table takes precedence over defaults and stored preferences.

    overrides = {
      automation = {
        autocast = true,
        autoskill = true,
        autoheal = false,
        autotarget = false,
      },
      healing = { spell = "auto", threshold = 0.80 },
      loot = { autojunk = true, autoalleg = true, alleg_bag = "alleg" },
      mday = { timezone_difference = 0 },
      recovery = { heal_bots = { "MyHealBot" }, routes = {} },
      ui = { chat = false },
    }

mday.timezone_difference is the number of hours subtracted from local time to obtain the AVATAR server date. Automated x/flash group requests run only on the sixth server day. Custom multi-step behavior must be an array of separate commands; semicolon command stacks are rejected.

For fleet setup, password handling, and leader-command safety, see [docs/MDAY.md](docs/MDAY.md).

## Running followers

Start named followers in separate Rune processes:

    .\tools\Start-Mday.ps1 -Name Tank,Healer,Caster

With no -Name, the script starts every real directory under profiles/. Ordinary automation is suppressed while disconnected, dead, sleeping, resting, recovering, or in a configured safe room.

## Updating

Your generated profiles, password, Rune stores, and logs are ignored by Git. Back them up anyway, then update the package:

    git pull --ff-only origin main

Restart Rune, or use /reload when the release notes say a reload is sufficient. If you install from a release archive into a new directory, update package_root in each private profile.lua. Review [CHANGELOG.md](CHANGELOG.md) before updating between beta versions.

## Commands

Run cmds in Rune for the complete built-in reference. Common commands include:

| Command | Purpose |
|---|---|
| autocast, autoskill, autoheal | Configure core combat and healing automation. |
| autokill, killstyle, autotarget, aoe | Control engagement and spell targeting. |
| autosurge, 1–5, s1–s5 | Configure or manually set surge. |
| autobuff, autofrenzy, autostance, stance | Control maintenance and physical policies. |
| ar, rescue | Configure rescue behavior. |
| preachup, prayer | Run or configure class-aware spell-up behavior. |
| dropjunk, autojunk, autoalleg, allegbag | Manage explicit loot hygiene. Unknown items are not dropped. |
| autofletch ..., autofletch stop | Run or stop sequential ammunition crafting. |
| dancepattern, nextdance, dancecheck | Control Bladedancer rotations. |
| chatwindow on/off, /affects [1-3] | Enable the optional chat pane or show affect status. |
| vago, /vago status/queue/refresh/version | Inspect package and GMCP state. |
| recovery status/cancel/retry, vtrace on/off | Diagnose guarded recovery and scheduler actions. |

Preference-changing aliases save through Rune's durable store and are tagged to the active character identity.

## Known beta limitations

- Live Rune/AVATAR validation remains outstanding for several text triggers, exact affect names, GMCP timing, UI sizing/colors, reconnect behavior, and class-specific feedback.
- The guarded Hero cloud recovery route is included; no blind or unguarded Lord route is shipped.
- Mapping, full inventory databases/reports, cross-process IPC, rich Mudlet-style GUI, run statistics, and cosmetic triggers are intentionally deferred or omitted.
- Class/race behavior is broad but should be supervised until its row is live-validated in [PORTING.md](PORTING.md).
- Rune process/CPU/network benchmarking for large fleets remains pending.

## Testing and contributing

Run the standalone suite from the repository root:

    lua tests/run.lua

When Rune is available, use /test &lt;line&gt; for trigger captures and /reload to confirm registrations do not stack. GameLoop and class-policy changes should also follow [GAMELOOP.md](GAMELOOP.md).

Please report bugs and include sanitized reproduction details through [GitHub Issues](https://github.com/raretypeoffox/VagoRunePack/issues). Never attach passwords, real profiles, Rune stores, or logs containing credentials.

## License

VagoRunePack is released under the [MIT License](LICENSE).
