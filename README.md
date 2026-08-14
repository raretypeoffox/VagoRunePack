# VagoRunePack

**Lightweight, fast, Rune-native AVATAR package built especially for MDAY.**

VagoRunePack helps you play AVATAR MUD in [Rune](https://runemud.com) with familiar VagoPack commands, responsive character support, and a clean interface. Run each character in its own Rune process while sharing the same package across your roster.

Already using Mudlet? Use [VagoPack](https://github.com/raretypeoffox/vagonuth-package) instead.

[Download the current beta from GitHub Releases](https://github.com/raretypeoffox/VagoRunePack/releases)

![VagoRunePack command overview](docs/images/VagoRunePack-AllTheCmdsYouKnowAndLove.png)

*Familiar commands and compact diagnostics in Rune.*

![VagoRunePack chat dropdown window](docs/images/VagoRunePack-ChatDropDownWindow.png)

*The optional filterable chat pane*

## Features

- Support for 27 AVATAR classes, with class- and race-aware combat, healing, rescue, buffs, stances, QI, and Bladedancer dances.
- Command handling that accounts for game lag
- Familiar controls including autokill, killstyle, autocast, autotarget, autoskill and autoheal
- Group-leader commands to control your groupmates
- A compact status bar and `/affects` panel, plus an optional searchable chat pane.
- Separate profiles for every character, with PowerShell helpers that make MDAY follower groups easier to launch and manage.
- Reliable `/reload` support, so reloading the package does not duplicate triggers or callbacks.


## Requirements

- [Rune](https://runemud.com), targeting version **0.8.0**. Follow the official [Rune installation guide](https://runemud.com/getting-started/installation/).
- An AVATAR MUD character with GMCP enabled.
- Windows PowerShell or PowerShell 7 for the included profile helpers. The package itself is Lua and runs inside Rune (i.e. compatible with Mac and Linux).
- Lua 5.4 or a compatible Lua interpreter only if you want to run the standalone tests.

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


For fleet setup, password handling, and leader-command safety, see [docs/MDAY.md](docs/MDAY.md).

## Running followers

Start named followers in separate Rune processes:

    .\tools\Start-Mday.ps1 -Name Tank,Healer,Caster

With no -Name, the script starts every real directory under profiles/.

## Updating

Your generated profiles, password, Rune stores, and logs are ignored by Git. Back them up anyway, then update the package:

    git pull --ff-only origin main

Restart Rune, or use /reload when the release notes say a reload is sufficient. If you install from a release archive into a new directory, update package_root in each private profile.lua. Review [CHANGELOG.md](CHANGELOG.md) before updating between beta versions.

## Commands

Run cmds in Rune for the complete built-in reference. Common commands include:

| Command | Purpose |
|---|---|
| autocast, autoskill, autoheal | Configure core combat and healing. |
| autokill, killstyle, autotarget, aoe | Control engagement and spell targeting. |
| autosurge, 1–5, s1–s5 | Configure or manually set surge. |
| autobuff, autofrenzy, autostance, stance | Control maintenance and physical policies. |
| ar, rescue | Configure rescue behavior. |
| preachup, prayer | Run or configure class-aware spell-up behavior. |
| pantheon, kinetic, highmagick, stratum | Configure class-specific spell and enhancer choices. |
| dancepattern, nextdance, dancecheck | Control Bladedancer rotations. |
| chatwindow on/off, /affects [1-3] | Enable the optional chat pane or show affect status. |
| vago, /vago status/queue/refresh/version | Inspect package and GMCP state. |


Preference-changing aliases save through Rune's durable store and are tagged to the active character identity.


## Testing and contributing


Please report bugs and include sanitized reproduction details through [GitHub Issues](https://github.com/raretypeoffox/VagoRunePack/issues). Never attach passwords, real profiles, Rune stores, or logs containing credentials.

## License

VagoRunePack is released under the [MIT License](LICENSE).
