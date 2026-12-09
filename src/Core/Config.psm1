Set-StrictMode -Version Latest

function Get-CfaAppMeta {
    [CmdletBinding()]
    param()
    return [pscustomobject]@{
        Name        = 'Windows CFA Manager'
        ShortName   = 'CFA Manager'
        Publisher   = 'HELIX Origin'
        Org         = 'HELIX-Origin-Dev'
        RepoUrl     = 'https://github.com/HELIX-Origin-Dev/windows-cfa-manager'
        DocsUrl     = 'https://windows-cfa-manager.helix-origin.club/'
        PsEdition   = $PSVersionTable.PSEdition
        PsVersion   = $PSVersionTable.PSVersion.ToString()
    }
}

function Get-CfaAppDirs {
    [CmdletBinding()]
    param()

    $roamingBase = if ($env:APPDATA) { $env:APPDATA } else { Join-Path $HOME 'AppData\Roaming' }
    $localBase   = if ($env:LOCALAPPDATA) { $env:LOCALAPPDATA } else { Join-Path $HOME 'AppData\Local' }

    $configDir = Join-Path (Join-Path $roamingBase 'HELIX Origin') 'Windows CFA Manager'
    $dataDir   = Join-Path (Join-Path $localBase 'HELIX Origin') 'Windows CFA Manager'
    $backupDir = Join-Path $dataDir 'Backups'
    $logDir    = Join-Path $dataDir 'Logs'

    foreach ($d in @($configDir, $dataDir, $backupDir, $logDir)) {
        try {
            if (-not (Test-Path -LiteralPath $d -ErrorAction SilentlyContinue)) {
                $null = New-Item -ItemType Directory -Path $d -Force -ErrorAction SilentlyContinue
            }
        } catch {
            # Non-fatal in read-only or restricted user profiles
        }
    }

    return [pscustomobject]@{
        ConfigDir = $configDir
        DataDir   = $dataDir
        BackupDir = $backupDir
        LogDir    = $logDir
        PolicyFile = Join-Path $configDir 'policy.json'
    }
}

function Get-DefaultSafetyPolicy {
    [CmdletBinding()]
    param()

    return [pscustomobject]@{
        BlockLolbins              = $true
        BlockTempAndDownloads     = $true
        BlockNetworkAndRemovable  = $true
        RequirePeHeader           = $true
        FlagUnsignedAsHighRisk    = $false
        FlagWritableParentDir     = $true
        PreselectSafeOnly         = $true
        AutoBackupBeforeChanges   = $true
        ScanRecursiveMaxDepth     = 4
        ExcludeUpdaterNames       = $true
    }
}

function Get-SafetyPolicy {
    [CmdletBinding()]
    param()

    $defaults = Get-DefaultSafetyPolicy
    $dirs = Get-CfaAppDirs
    try {
        if (-not (Test-Path -LiteralPath $dirs.PolicyFile -ErrorAction SilentlyContinue)) {
            return $defaults
        }
    } catch {
        return $defaults
    }

    try {
        $raw = Get-Content -LiteralPath $dirs.PolicyFile -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($prop in $defaults.PSObject.Properties) {
            if ($null -ne $raw.PSObject.Properties[$prop.Name]) {
                $defaults.($prop.Name) = $raw.($prop.Name)
            }
        }
    } catch {
        # Fallback cleanly to defaults if policy JSON is corrupt
    }
    return $defaults
}

function Save-SafetyPolicy {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [psobject]$Policy
    )

    $dirs = Get-CfaAppDirs
    $json = $Policy | ConvertTo-Json -Depth 4
    Set-Content -LiteralPath $dirs.PolicyFile -Value $json -Encoding UTF8
}

Export-ModuleMember -Function @(
    'Get-CfaAppMeta',
    'Get-CfaAppDirs',
    'Get-DefaultSafetyPolicy',
    'Get-SafetyPolicy',
    'Save-SafetyPolicy'
)
