[CmdletBinding()]
param(
    [Parameter(Mandatory)][SecureString]$Password,
    [string]$PackageRoot = (Split-Path $PSScriptRoot -Parent)
)

$packagePath = (Resolve-Path -LiteralPath $PackageRoot).Path
$target = Join-Path (Join-Path $packagePath 'profiles') 'password.txt'
$credential = [PSCredential]::new('vago', $Password)
$plain = $credential.GetNetworkCredential().Password
if ([string]::IsNullOrEmpty($plain) -or $plain.Contains([char]10) -or $plain.Contains([char]13)) {
    throw 'Password must be a non-empty single line.'
}
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText($target, $plain, $utf8NoBom)
Write-Output ('Updated shared Vago password: ' + $target)
