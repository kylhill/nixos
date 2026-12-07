#Requires -RunAsAdministrator

param(
    [string]$Distro = 'Ubuntu',
    [string]$LinuxUser = 'kyleh'
)

$ErrorActionPreference = 'Stop'
$failures = @()

function Invoke-NativeUpdate {
    param([string]$Command, [string[]]$Arguments)
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command failed with exit code $LASTEXITCODE." }
}

function Invoke-UpdateStep {
    param(
        [string]$Name,
        [scriptblock]$Action
    )

    Write-Host "Updating $Name..."
    try {
        & $Action
    } catch {
        Write-Error $_ -ErrorAction Continue
        $script:failures += $Name
    }
}

if (-not (Get-Command winget.exe -ErrorAction SilentlyContinue)) {
    throw 'WinGet is required. Install or update App Installer from Microsoft Store, then rerun this script.'
}
if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
    throw 'WSL is required.'
}

$installedDistros = @(& wsl.exe --list --quiet 2>&1)
if ($LASTEXITCODE -ne 0) {
    throw "Could not list WSL distributions: $($installedDistros -join [Environment]::NewLine)"
}
$installedDistros = @($installedDistros | ForEach-Object { $_.ToString().Replace("`0", '').Trim() })
if ($installedDistros -notcontains $Distro) {
    throw "WSL distribution '$Distro' is not installed."
}

Invoke-UpdateStep 'WinGet packages' {
    Invoke-NativeUpdate winget.exe @('upgrade', '--all', '--silent', '--accept-package-agreements',
        '--accept-source-agreements', '--disable-interactivity')
}

Invoke-UpdateStep 'WSL runtime' {
    Invoke-NativeUpdate wsl.exe @('--update')
}

Invoke-UpdateStep "$Distro packages" {
    Invoke-NativeUpdate wsl.exe @('--distribution', $Distro, '--user', 'root', '--exec', '/bin/sh', '-c',
        'apt-get update && DEBIAN_FRONTEND=noninteractive apt-get -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold full-upgrade')
}

$wslHome = @('--distribution', $Distro, '--user', $LinuxUser, '--cd', '~', '--exec')
foreach ($repo in 'nixos', 'dotfiles') {
    Invoke-UpdateStep "$repo checkout" {
        Invoke-NativeUpdate wsl.exe ($wslHome + @('env', '-u', 'SSH_AUTH_SOCK',
            'bash', './nixos/scripts/update-wsl-repo.sh', $repo))
    }
}

if ($failures -contains 'nixos checkout' -or $failures -contains 'dotfiles checkout') {
    Write-Warning 'Skipping Home Manager and Windows SSH configuration because a required checkout failed.'
} else {
    Invoke-UpdateStep 'WSL Home Manager' {
        Invoke-NativeUpdate wsl.exe ($wslHome + @('env', '-u', 'SSH_AUTH_SOCK', './nixos/apply.sh', 'switch'))
    }
    Invoke-UpdateStep 'Windows SSH configuration' {
        $provisioner = @(Invoke-NativeUpdate wsl.exe ($wslHome + @('wslpath', '-aw', './nixos/windows/provision-ssh-config.ps1')))
        if ($provisioner.Count -ne 1 -or -not $provisioner[0]) { throw 'Could not resolve the WSL SSH provisioner path.' }
        & ($provisioner[0].ToString().Trim()) -Distro $Distro -LinuxUser $LinuxUser
    }
}

if ($failures.Count -gt 0) {
    throw "Updates failed: $($failures -join ', ')."
}

Write-Host "Windows and $Distro maintenance complete. Restart Windows or WSL if an update requests it."
