[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[A-Za-z][A-Za-z0-9_-]*$')][string]$Name,
    [string]$Password,
    [string]$PackageRoot = (Split-Path $PSScriptRoot -Parent)
)

$packagePath = (Resolve-Path -LiteralPath $PackageRoot).Path
$profilesPath = Join-Path $packagePath 'profiles'
$templatePath = Join-Path $profilesPath '_template'
$targetPath = Join-Path $profilesPath $Name
if (Test-Path -LiteralPath $targetPath) { throw ('Profile already exists: ' + $targetPath) }

function ConvertTo-LuaString([string]$Value) {
    return $Value.Replace('\', '\\').Replace(([char]34).ToString(), ('\' + [char]34)).Replace(([char]13).ToString(), '\r').Replace(([char]10).ToString(), '\n')
}

New-Item -ItemType Directory -Path $targetPath | Out-Null
Copy-Item -LiteralPath (Join-Path $templatePath 'init.lua') -Destination $targetPath
$profileText = Get-Content -Raw -LiteralPath (Join-Path $templatePath 'profile.lua')
$profileText = $profileText.Replace('__CHARACTER__', (ConvertTo-LuaString $Name))
$passwordLua = if ($PSBoundParameters.ContainsKey('Password')) {
    '"' + (ConvertTo-LuaString $Password) + '"'
} else {
    'nil'
}
$profileText = $profileText.Replace('__PASSWORD__', $passwordLua)
$profileText = $profileText.Replace('__PACKAGE_ROOT__', (ConvertTo-LuaString $packagePath))
$profileFile = Join-Path $targetPath 'profile.lua'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText($profileFile, $profileText, $utf8NoBom)
Write-Output ('Created isolated Rune profile: ' + $targetPath)
