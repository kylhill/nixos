param(
    [string]$Distro = 'Ubuntu',
    [string]$LinuxUser = 'kyleh',
    [string]$DotfilesConfig
)

$ErrorActionPreference = 'Stop'

if (-not $DotfilesConfig) {
    $paths = @(& wsl.exe --distribution $Distro --user $LinuxUser --cd '~' --exec wslpath -aw ./dotfiles/ssh/config)
    if ($LASTEXITCODE -ne 0 -or $paths.Count -ne 1 -or -not $paths[0]) {
        throw 'Could not resolve ~/dotfiles/ssh/config in WSL.'
    }
    $DotfilesConfig = $paths[0].ToString().Trim()
}

$ssh = Join-Path $env:WINDIR 'System32/OpenSSH/ssh.exe'
$sshDirectory = Join-Path $env:USERPROFILE '.ssh'
$dropIns = Join-Path $sshDirectory 'config.d'
$managed = @(
    @{ Source = (Join-Path $PSScriptRoot 'id_ed25519-admin.pub'); Path = 'id_ed25519-admin.pub' },
    @{ Source = (Join-Path $PSScriptRoot 'ssh-windows.conf'); Path = 'config.d/10-windows.conf' },
    @{ Source = $DotfilesConfig; Path = 'config' }
)

foreach ($file in $managed) {
    if (-not (Test-Path -LiteralPath $file.Source -PathType Leaf)) {
        throw "SSH configuration source is missing: $($file.Source)"
    }
}

New-Item -ItemType Directory -Path $sshDirectory -Force | Out-Null
$stage = Join-Path $sshDirectory ('.config-stage-' + [Guid]::NewGuid().ToString('N'))
$stageDropIns = Join-Path $stage 'config.d'
New-Item -ItemType Directory -Path $stageDropIns -Force | Out-Null
$installed = [Collections.Generic.List[hashtable]]::new()
$keepStage = $false
try {
    if (Test-Path -LiteralPath $dropIns -PathType Container) {
        Get-ChildItem -LiteralPath $dropIns -Filter '*.conf' -File -Force |
            ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $stageDropIns }
    }
    foreach ($file in $managed) {
        Copy-Item -LiteralPath $file.Source -Destination (Join-Path $stage $file.Path) -Force
    }

    # Replace the portable Include only for validation, using its original position
    # and the real drop-in names so first-match and additive settings are preserved.
    $portable = [IO.File]::ReadAllText((Join-Path $stage 'config'))
    $include = '(?im)^[ \t]*Include[ \t]+~/\.ssh/config\.d/\*\.conf[ \t]*\r?$'
    if ([regex]::Matches($portable, $include).Count -ne 1) {
        throw 'The portable SSH config must include ~/.ssh/config.d/*.conf exactly once.'
    }
    $candidate = Join-Path $stage 'candidate'
    $candidateText = [regex]::Replace($portable, $include, {
        'Include "' + $stageDropIns.Replace('\', '/') + '/*.conf"'
    })
    if ($env:ProgramData) {
        $systemConfig = Join-Path $env:ProgramData 'ssh/ssh_config'
        if (Test-Path -LiteralPath $systemConfig -PathType Leaf) {
            $candidateText += "`nHost *`n" + '    Include "' + $systemConfig.Replace('\', '/') + '"' + "`n"
        }
    }
    [IO.File]::WriteAllText($candidate, $candidateText)

    $destinations = @(
        @{ Name = 'syntax'; HostName = 'syntax.tacomafia.net'; Forward = 'yes'; Port = '22'; User = 'kyleh' },
        @{ Name = 'syntax.l.tacomafia.net'; Forward = 'yes'; Port = '22'; User = 'kyleh' },
        @{ Name = '192.168.1.30'; Forward = 'yes'; Port = '22'; User = 'kyleh' },
        @{ Name = 'gateway'; HostName = 'gateway.l.tacomafia.net'; Forward = 'yes'; Port = '22'; User = 'kyleh' },
        @{ Name = 'oci'; HostName = 'oci.vpn.tacomafia.net'; Forward = 'yes'; Port = '22'; User = 'kyleh' },
        @{ Name = '192.168.6.6'; Forward = 'yes'; Port = '22'; User = 'kyleh' },
        @{ Name = 'git.tacomafia.net'; Port = '2222'; User = 'git' },
        @{ Name = 'github.com'; Port = '22'; User = 'git'; Tofu = $false },
        @{ Name = 'htpc2'; HostName = 'htpc2.l.tacomafia.net'; Port = '22'; User = 'root' },
        @{ Name = 'wap2'; HostName = 'wap2.l.tacomafia.net'; Port = '22'; User = 'kyleh'; Legacy = $true }
    )
    foreach ($destination in $destinations) {
        $name = $destination.Name
        $effective = @(& $ssh -G -T -F $candidate $name)
        if ($LASTEXITCODE -ne 0) { throw "OpenSSH rejected the candidate configuration for $name." }
        $settings = @{}
        foreach ($line in $effective) {
            $setting, $value = $line -split ' ', 2
            $settings[$setting] += @($value)
        }
        $expected = @{
            hostname = $(if ($destination['HostName']) { $destination['HostName'] } else { $name })
            forwardagent = $(if ($destination['Forward']) { $destination['Forward'] } else { 'no' })
            identityfile = $(if ($destination['Legacy']) { '~/.ssh/ubnt-20220508' } else { '~/.ssh/id_ed25519-admin.pub' })
            identitiesonly = 'yes'
            port = $destination.Port
            user = $destination.User
            controlpersist = 'no'
            hashknownhosts = 'yes'
        }
        if ($destination['Tofu'] -ne $false) { $expected.stricthostkeychecking = 'accept-new' }
        foreach ($setting in $expected.Keys) {
            if (($settings[$setting] -join ' ') -cne $expected[$setting]) {
                throw "Unexpected $setting for $name in the candidate SSH configuration. Check config.d for overrides."
            }
        }
        if ($destination['Legacy'] -and
            ('ssh-rsa' -notin ($settings.hostkeyalgorithms -split ',') -or
             'ssh-rsa' -notin ($settings.pubkeyacceptedalgorithms -split ','))) {
            throw "The candidate SSH configuration lost the legacy RSA exception for $name."
        }
    }

    New-Item -ItemType Directory -Path $dropIns -Force | Out-Null
    foreach ($file in $managed) {
        $source = Join-Path $stage $file.Path
        $target = Join-Path $sshDirectory $file.Path
        $previous = "$source.previous"
        if (Test-Path -LiteralPath $target -PathType Leaf) {
            if ((Get-FileHash -LiteralPath $target).Hash -eq (Get-FileHash -LiteralPath $source).Hash) { continue }
            [IO.File]::Replace($source, $target, $previous)
            $installed.Add(@{ Target = $target; Previous = $previous })
        } else {
            [IO.File]::Move($source, $target)
            $installed.Add(@{ Target = $target; Previous = $null })
        }
    }
    if ($installed.Count) { Write-Host "Installed Windows OpenSSH configuration in $sshDirectory" }
} catch {
    $installError = $_
    for ($index = $installed.Count - 1; $index -ge 0; $index--) {
        $file = $installed[$index]
        try {
            if ($file.Previous) {
                [IO.File]::Replace($file.Previous, $file.Target, [NullString]::Value)
            } else {
                [IO.File]::Delete($file.Target)
            }
        } catch {
            $keepStage = $true
            Write-Warning "Could not restore $($file.Target). Recovery files remain in $stage. $_"
        }
    }
    throw $installError
} finally {
    if (-not $keepStage) { Remove-Item -LiteralPath $stage -Recurse -Force }
}
