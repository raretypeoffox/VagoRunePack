[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[A-Za-z][A-Za-z0-9_-]*$')][string]$Name,
    [string]$RunePath = 'rune',
    [string]$ServerHost = 'avatar.outland.org',
    [int]$Port = 3000,
    [string]$PackageRoot = (Split-Path $PSScriptRoot -Parent)
)

$profilePath = Join-Path (Join-Path $PackageRoot 'profiles') $Name
if (-not (Test-Path -LiteralPath (Join-Path $profilePath 'init.lua'))) { throw ('Profile not found: ' + $profilePath) }
& $RunePath --config-dir $profilePath $ServerHost $Port
