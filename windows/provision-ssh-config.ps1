param(
    [string]$DotfilesConfig = (Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'dotfiles\ssh\config')
)

$ErrorActionPreference = 'Stop'

$sshDirectory = Join-Path $env:USERPROFILE '.ssh'
$target = Join-Path $sshDirectory 'config'
$backup = Join-Path $sshDirectory 'config.pre-bootstrap.bak'

if (-not (Test-Path $DotfilesConfig -PathType Leaf)) {
    throw "Dotfiles SSH config is missing: $DotfilesConfig. Use a sibling dotfiles checkout or pass -DotfilesConfig."
}
New-Item -ItemType Directory -Path $sshDirectory -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $sshDirectory 'config.d') -Force | Out-Null

Copy-Item (Join-Path $PSScriptRoot 'ssh-windows.conf') (Join-Path $sshDirectory 'config.d\10-windows.conf') -Force
Copy-Item (Join-Path $PSScriptRoot 'id_ed25519-admin.pub') (Join-Path $sshDirectory 'id_ed25519-admin.pub') -Force

if ((Test-Path $target -PathType Leaf) -and
    (Get-FileHash $target).Hash -eq (Get-FileHash $DotfilesConfig).Hash) {
    return
}
if ((Test-Path $target -PathType Leaf) -and -not (Test-Path $backup)) {
    Copy-Item $target $backup
}
Copy-Item $DotfilesConfig $target -Force
Write-Host "Installed Windows SSH client config at $target"
