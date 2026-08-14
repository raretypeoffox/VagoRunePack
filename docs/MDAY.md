# Running isolated MDAY followers

VagoRunePack is designed so each follower can run in its own Rune process and config directory while all followers load the same package source. This keeps Rune stores, command history, UI state, and character preferences isolated.

## Create profiles

From the repository root on Windows:

    .\tools\Set-SharedPassword.ps1 -Password (Read-Host -AsSecureString)
    .\tools\New-Profile.ps1 -Name Tank
    .\tools\New-Profile.ps1 -Name Healer
    .\tools\New-Profile.ps1 -Name Caster

Generated profiles live under profiles/&lt;character&gt;/. They are intentionally ignored by Git. Each contains an init.lua loader and a profile.lua with the character name, package path, optional per-character password, and configuration overrides.

The shared password file is convenient for a private machine but is plaintext at rest. Restrict access to the repository directory. A password in profile.lua takes precedence over the shared file. Vago sends a password only after the matching AVATAR login prompts and sends nothing when no password is configured.

Do not use pwd &lt;password&gt; when command-history recovery is unacceptable. Prefer the SecureString PowerShell helper above.

## Configure each follower

Review profiles/&lt;character&gt;/profile.lua before first use. Keep the chat pane off for headless followers unless its history is useful. Set healing targets, rescue lists, spells, class options, and any guarded recovery route per character.

MDAY-only authenticated x/flash requests use the AVATAR server date. Configure the local-to-server offset in hours:

    overrides = {
      mday = { timezone_difference = 0 },
    }

The offset is subtracted from local time. Automated requests are accepted only on the sixth server day; manual flash &lt;command&gt; remains available on other days.

## Start the fleet

Start selected profiles:

    .\tools\Start-Mday.ps1 -Name Tank,Healer,Caster

Omit -Name to start every non-template directory under profiles/. Pass -RunePath if rune is not on PATH.

Each process connects to avatar.outland.org:3000. To use a different host or port for one character, start it with Start-Profile.ps1 -ServerHost ... -Port ....

## Trust boundary

Group tells are untrusted input. Vago accepts automated follower instructions only when the speaker matches the current leader from Char.Group.List and the text matches a built-in allowlist. Unknown text is never executed, and arbitrary Lua or custom GameLoop commands are not supported.

Ordinary automation pauses while disconnected, dead, sleeping, resting, recovering, or in a configured safe room. Every automated command uses the shared scheduler, which keeps one action in flight and respects GMCP lag.

## Operating checklist

1. Start one non-critical follower first and confirm its identity with vago.
2. Use /vago refresh if GMCP state has not populated.
3. Confirm the group leader and rescue/healing configuration before enabling automation.
4. Enable features incrementally and use vtrace on while validating a new class.
5. Keep credentials, real profiles, stores, and logs out of bug reports.
6. Use /reload after package updates and confirm registrations remain singular.

This beta has broad standalone coverage, but live Rune/AVATAR validation is still incomplete. Consult PORTING.md before relying on a class-specific or recovery behavior.
