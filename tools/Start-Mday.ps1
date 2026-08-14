[CmdletBinding()]
param(
    [string[]]$Name,
    [string]$RunePath = 'rune',
    [string]$PackageRoot = (Split-Path $PSScriptRoot -Parent)
)

$profilesPath = Join-Path $PackageRoot 'profiles'
if (-not $Name -or $Name.Count -eq 0) {
    $Name = Get-ChildItem -LiteralPath $profilesPath -Directory |
        Where-Object { $_.Name -ne '_template' } | Select-Object -ExpandProperty Name
}
foreach ($character in $Name) {
    $profilePath = Join-Path $profilesPath $character
    if (-not (Test-Path -LiteralPath (Join-Path $profilePath 'init.lua'))) {
        Write-Warning ('Skipping missing profile: ' + $character)
        continue
    }
    $quotedProfilePath = [char]34 + $profilePath + [char]34
    Start-Process -FilePath $RunePath -ArgumentList @('--config-dir', $quotedProfilePath, 'avatar.outland.org', '3000')
}
