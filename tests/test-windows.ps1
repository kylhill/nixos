# Parser and mocked orchestration checks. Never invoke native Windows tools,
# install packages, change WSL, provision credentials, or apply configuration.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoDir = Split-Path $PSScriptRoot -Parent

foreach ($file in @((Get-ChildItem (Join-Path $repoDir 'windows') -Filter '*.ps1').FullName) + $PSCommandPath) {
    $tokens = $null
    $parseErrors = $null
    $null = [Management.Automation.Language.Parser]::ParseFile($file, [ref]$tokens, [ref]$parseErrors)
    if ($parseErrors.Count -gt 0) {
        throw "PowerShell syntax failed for ${file}: $($parseErrors.Message -join '; ')"
    }
}

$fixtureDir = [IO.Directory]::CreateTempSubdirectory('nixos-windows-').FullName
try {
    # Strip the administrator requirement only from disposable test copies.
    # The original scripts above are parsed with every directive intact.
    foreach ($name in 'verify.ps1', 'update.ps1', 'bootstrap.ps1') {
        $content = Get-Content (Join-Path $repoDir "windows/$name") -Raw
        $content = $content -replace '(?im)^#Requires -RunAsAdministrator\r?\n', ''
        Set-Content (Join-Path $fixtureDir $name) $content
    }
    Copy-Item (Join-Path $repoDir 'windows/*.winget') $fixtureDir
    $provisionerPath = Join-Path $fixtureDir 'updated-provisioner.ps1'
    @'
param($Distro, $LinuxUser)
$global:NixosWindowsFixture.calls.Add("provision $Distro $LinuxUser")
if ($global:NixosWindowsFixture.failProvision) { throw 'fixture SSH validation failure' }
'@ | Set-Content $provisionerPath
    foreach ($file in Get-ChildItem $fixtureDir -Filter '*.winget') { $file.IsReadOnly = $false }

    @'
$global:NixosWindowsFixture.calls.Add('provision agent')
'@ | Set-Content (Join-Path $fixtureDir 'provision-ssh-agent.ps1')
    @'
param($Distro, $LinuxUser)
$global:NixosWindowsFixture.calls.Add("bootstrap WSL $Distro $LinuxUser")
exit $global:NixosWindowsFixture.bootstrapExit
'@ | Set-Content (Join-Path $fixtureDir 'bootstrap-wsl.ps1')

    $global:NixosWindowsFixture = @{
        Calls = [Collections.Generic.List[string]]::new()
        FailWinget = ''
        FailWsl = ''
        FailProvision = $false
        BootstrapExit = 0
        InstalledDistros = @("Ubuntu`0")
    }
    function winget.exe {
        $call = "winget $($args -join ' ')"
        $global:NixosWindowsFixture.calls.Add($call)
        $global:LASTEXITCODE = if ($global:NixosWindowsFixture.failWinget -and $call -like "*$($global:NixosWindowsFixture.failWinget)*") { 17 } else { 0 }
    }
    function wsl.exe {
        $call = "wsl $($args -join ' ')"
        $global:NixosWindowsFixture.calls.Add($call)
        $global:LASTEXITCODE = if ($global:NixosWindowsFixture.failWsl -and $call -like "*$($global:NixosWindowsFixture.failWsl)*") { 18 } else { 0 }
        if (($args -join ' ') -eq '--list --quiet') { $global:NixosWindowsFixture.installedDistros }
        if ($call -like '*wslpath -aw ./nixos/windows/provision-ssh-config.ps1') { $provisionerPath }
    }
    function Invoke-Case {
        param([string]$Name, [hashtable]$Arguments, [string]$ExpectedError = '')
        $global:NixosWindowsFixture.calls.Clear()
        $message = ''
        try {
            & (Join-Path $fixtureDir $Name) @Arguments *> $null
        } catch {
            $message = $_.Exception.Message
        }
        if ($ExpectedError) {
            if ($message -notlike "*$ExpectedError*") {
                throw "Expected '$ExpectedError', got '$message': $Name"
            }
        } elseif ($message) {
            throw "Unexpected failure in ${Name}: $message"
        }
    }
    function Assert-Calls {
        param([string[]]$Expected)
        if (($global:NixosWindowsFixture.calls -join "`n") -cne ($Expected -join "`n")) {
            throw "Expected calls:`n$($Expected -join "`n")`nActual calls:`n$($global:NixosWindowsFixture.calls -join "`n")"
        }
    }

    Invoke-Case verify.ps1 @{ Scope = 'Configuration' }
    Assert-Calls @("winget configure test -f $(Join-Path $fixtureDir 'configuration.winget')")
    Invoke-Case verify.ps1 @{ Scope = 'Packages'; Profile = 'Home' }
    Assert-Calls @(
        "winget configure test -f $(Join-Path $fixtureDir 'packages-common.winget')",
        "winget configure test -f $(Join-Path $fixtureDir 'packages-home.winget')"
    )
    Invoke-Case verify.ps1 @{ Profile = 'Work' }
    Assert-Calls @(
        "winget configure test -f $(Join-Path $fixtureDir 'configuration.winget')",
        "winget configure test -f $(Join-Path $fixtureDir 'packages-common.winget')",
        "winget configure test -f $(Join-Path $fixtureDir 'packages-work.winget')"
    )
    Invoke-Case verify.ps1 @{ Scope = 'Packages' } '-Profile Home or Work is required'
    Assert-Calls @()
    Remove-Item (Join-Path $fixtureDir 'packages-work.winget')
    Invoke-Case verify.ps1 @{ Profile = 'Work' } 'WinGet configuration is missing'
    Assert-Calls @()
    Copy-Item (Join-Path $repoDir 'windows/packages-work.winget') $fixtureDir
    (Get-Item (Join-Path $fixtureDir 'packages-work.winget')).IsReadOnly = $false
    $global:NixosWindowsFixture.failWinget = 'configuration.winget'
    Invoke-Case verify.ps1 @{ Profile = 'Home' } 'exit code 17'
    Assert-Calls @("winget configure test -f $(Join-Path $fixtureDir 'configuration.winget')")
    $global:NixosWindowsFixture.failWinget = ''

    $updateCalls = @(
        'wsl --list --quiet',
        'winget upgrade --all --silent --accept-package-agreements --accept-source-agreements --disable-interactivity',
        'wsl --update',
        'wsl --distribution Ubuntu --user root --exec /bin/sh -c apt-get update && DEBIAN_FRONTEND=noninteractive apt-get -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold full-upgrade',
        'wsl --distribution Ubuntu --user kyleh --cd ~ --exec env -u SSH_AUTH_SOCK bash ./nixos/scripts/update-wsl-repo.sh nixos',
        'wsl --distribution Ubuntu --user kyleh --cd ~ --exec env -u SSH_AUTH_SOCK bash ./nixos/scripts/update-wsl-repo.sh dotfiles',
        'wsl --distribution Ubuntu --user kyleh --cd ~ --exec env -u SSH_AUTH_SOCK ./nixos/apply.sh switch',
        'wsl --distribution Ubuntu --user kyleh --cd ~ --exec wslpath -aw ./nixos/windows/provision-ssh-config.ps1',
        'provision Ubuntu kyleh'
    )
    Invoke-Case update.ps1 @{}
    Assert-Calls $updateCalls
    $global:NixosWindowsFixture.failWinget = 'upgrade'
    Invoke-Case update.ps1 @{} 'Updates failed: WinGet packages'
    Assert-Calls $updateCalls
    $global:NixosWindowsFixture.failWsl = '--update'
    Invoke-Case update.ps1 @{} 'Updates failed: WinGet packages, WSL runtime'
    Assert-Calls $updateCalls
    $global:NixosWindowsFixture.failWinget = ''
    $global:NixosWindowsFixture.failWsl = 'update-wsl-repo.sh nixos'
    Invoke-Case update.ps1 @{} 'Updates failed: nixos checkout'
    Assert-Calls $updateCalls[0..5]
    $global:NixosWindowsFixture.failWsl = 'update-wsl-repo.sh dotfiles'
    Invoke-Case update.ps1 @{} 'Updates failed: dotfiles checkout'
    Assert-Calls $updateCalls[0..5]
    $global:NixosWindowsFixture.failWsl = 'apply.sh switch'
    $global:NixosWindowsFixture.failProvision = $true
    Invoke-Case update.ps1 @{} 'Updates failed: WSL Home Manager, Windows SSH configuration'
    Assert-Calls $updateCalls
    $global:NixosWindowsFixture.failProvision = $false
    $global:NixosWindowsFixture.failWsl = ''
    $global:NixosWindowsFixture.installedDistros = @('Ubuntu-Work')
    Invoke-Case update.ps1 @{ Distro = 'Ubuntu-Work'; LinuxUser = 'operator' }
    Assert-Calls ($updateCalls -replace 'Ubuntu', 'Ubuntu-Work' -replace 'kyleh', 'operator')
    $global:NixosWindowsFixture.installedDistros = @('Ubuntu')
    $global:NixosWindowsFixture.failWsl = '--list'
    Invoke-Case update.ps1 @{} 'Could not list WSL distributions'
    Assert-Calls @('wsl --list --quiet')
    $global:NixosWindowsFixture.failWsl = ''
    $global:NixosWindowsFixture.installedDistros = @('Other')
    Invoke-Case update.ps1 @{} "WSL distribution 'Ubuntu' is not installed"
    Assert-Calls @('wsl --list --quiet')
    $bootstrapCalls = @(
        'winget configure --enable',
        "winget configure -f $(Join-Path $fixtureDir 'configuration.winget') --accept-configuration-agreements --disable-interactivity",
        "winget configure -f $(Join-Path $fixtureDir 'packages-common.winget') --accept-configuration-agreements --disable-interactivity",
        "winget configure -f $(Join-Path $fixtureDir 'packages-home.winget') --accept-configuration-agreements --disable-interactivity",
        'provision agent',
        'bootstrap WSL Ubuntu-Work kyleh',
        'wsl --distribution Ubuntu-Work --user kyleh --cd ~ --exec wslpath -aw ./nixos/windows/provision-ssh-config.ps1',
        'provision Ubuntu-Work kyleh'
    )
    Invoke-Case bootstrap.ps1 @{ Profile = 'Home'; Distro = 'Ubuntu-Work' }
    Assert-Calls $bootstrapCalls
    $global:NixosWindowsFixture.bootstrapExit = 10
    Invoke-Case bootstrap.ps1 @{ Profile = 'Home'; Distro = 'Ubuntu-Work' }
    Assert-Calls $bootstrapCalls[0..5]
    Invoke-Case bootstrap.ps1 @{ Profile = 'Home'; Distro = 'Ubuntu-Work'; WindowsOnly = $true }
    Assert-Calls $bootstrapCalls[0..4]

    # Run the provisioner against a disposable profile with the host's OpenSSH
    # parser. Create fresh inputs so their modes come from the fixture umask
    # even when the source tree is group-writable or in the Nix store.
    $provision = Join-Path $fixtureDir 'provision-ssh-config.ps1'
    foreach ($name in 'provision-ssh-config.ps1', 'ssh-windows.conf', 'id_ed25519-admin.pub') {
        [IO.File]::WriteAllBytes((Join-Path $fixtureDir $name), [IO.File]::ReadAllBytes((Join-Path $repoDir "windows/$name")))
    }
    $env:USERPROFILE = Join-Path $fixtureDir 'Windows profile'
    $env:WINDIR = Join-Path $fixtureDir 'Windows'
    $fakeSSH = Join-Path $env:WINDIR 'System32/OpenSSH/ssh.exe'
    New-Item -ItemType Directory -Path (Split-Path $fakeSSH) -Force | Out-Null
    New-Item -ItemType SymbolicLink -Path $fakeSSH -Target (Get-Command ssh).Source | Out-Null
    $sshDirectory = Join-Path $env:USERPROFILE '.ssh'
    $dropIns = Join-Path $sshDirectory 'config.d'
    New-Item -ItemType Directory -Path $dropIns -Force | Out-Null
    $config = Join-Path $sshDirectory 'config'
    $knownHosts = Join-Path $sshDirectory 'known_hosts'
    $userDropIn = Join-Path $dropIns '20-user.conf'
    Set-Content $knownHosts 'existing host key'
    Set-Content $userDropIn 'Host personal.example'
    Set-Content $config 'Host previous.example'
    $portable = Join-Path $fixtureDir 'portable'
    [IO.File]::WriteAllBytes($portable, [IO.File]::ReadAllBytes((Join-Path $repoDir 'tests/fixtures/windows-ssh-config')))
    & $provision -DotfilesConfig $portable
    $installedHash = (Get-FileHash $config).Hash
    $installedTime = (Get-Item $config).LastWriteTimeUtc
    & $provision -DotfilesConfig $portable
    if ((Get-Item $config).LastWriteTimeUtc -ne $installedTime) { throw 'Idempotent update rewrote the installed config.' }

    Set-Content (Join-Path $dropIns '01-conflict.conf') @('Host syntax', '    ForwardAgent no')
    $rejected = $false
    try { & $provision -DotfilesConfig $portable } catch {
        if ($_.Exception.Message -notlike '*Unexpected forwardagent for syntax*') { throw }
        $rejected = $true
    }
    if (-not $rejected -or (Get-FileHash $config).Hash -ne $installedHash) { throw 'Conflicting drop-in was not rejected safely.' }
    Remove-Item (Join-Path $dropIns '01-conflict.conf')

    # A directory in place of the active main config fails the last install.
    # A changed earlier file must be restored even after that partial install.
    $windowsDropIn = Join-Path $dropIns '10-windows.conf'
    $publicKey = Join-Path $sshDirectory 'id_ed25519-admin.pub'
    (Get-Item $windowsDropIn).IsReadOnly = $false
    (Get-Item $publicKey).IsReadOnly = $false
    Add-Content $windowsDropIn '# prior Windows drop-in'
    Add-Content $publicKey '# prior selector'
    $priorHashes = (Get-FileHash $windowsDropIn, $publicKey).Hash -join ' '
    Move-Item $config "$config.saved"
    New-Item -ItemType Directory -Path $config | Out-Null
    $rejected = $false
    try { & $provision -DotfilesConfig $portable } catch { $rejected = $true }
    if (-not $rejected -or ((Get-FileHash $windowsDropIn, $publicKey).Hash -join ' ') -ne $priorHashes) {
        throw 'Partial install did not restore the earlier files.'
    }
    if ((Get-Content $knownHosts -Raw).Trim() -ne 'existing host key' -or
        (Get-Content $userDropIn -Raw).Trim() -ne 'Host personal.example') {
        throw 'Provisioning modified unrelated SSH files.'
    }
} finally {
    [IO.Directory]::Delete($fixtureDir, $true)
    Remove-Variable NixosWindowsFixture -Scope Global -ErrorAction SilentlyContinue
}
Write-Host 'Windows parser and orchestration fixtures passed.'
