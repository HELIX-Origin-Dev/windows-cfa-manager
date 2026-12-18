Set-StrictMode -Version Latest

<#
    Modular config (HELIX TUI standard): project-root `config/` folder with
    `policy.ini` ([policy] section, one key per scanner rule/feature).
    Hand-editable and portable with the app. Runtime data (backups/logs)
    stays in AppData. A legacy policy.json in the AppData config dir is
    still read as a fallback under policy.ini values.
#>

function Get-CfaConfigRoot {
    [CmdletBinding()]
    param([string]$RepoRoot = '')

    if ($RepoRoot) {
        return (Join-Path $RepoRoot 'config')
    }
    $moduleDir = $PSScriptRoot
    $repoDir = Split-Path -Parent (Split-Path -Parent $moduleDir)
    return (Join-Path $repoDir 'config')
}

function Read-CfaIniFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $sections = @{}
    if (-not (Test-Path -LiteralPath $Path)) { return $sections }

    $currentSection = ''
    $sections[$currentSection] = @{}
    foreach ($rawLine in (Get-Content -LiteralPath $Path)) {
        $line = $rawLine.Trim()
        if (-not $line -or $line.StartsWith(';') -or $line.StartsWith('#')) { continue }
        if ($line -match '^\[(.+)\]$') {
            $currentSection = $Matches[1].Trim()
            if (-not $sections.ContainsKey($currentSection)) {
                $sections[$currentSection] = @{}
            }
            continue
        }
        $eqIndex = $line.IndexOf('=')
        if ($eqIndex -lt 1) { continue }
        $key = $line.Substring(0, $eqIndex).Trim()
        $value = $line.Substring($eqIndex + 1).Trim()
        $sections[$currentSection][$key] = $value
    }
    return $sections
}

function Write-CfaIniFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,
        [Parameter(Mandatory = $true)]
        [object]$Sections
    )

    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($sectionName in $Sections.Keys) {
        if ($sectionName) {
            $lines.Add("[$sectionName]")
        }
        $section = $Sections[$sectionName]
        foreach ($key in $section.Keys) {
            $lines.Add("$key=$($section[$key])")
        }
        if ($sectionName) { $lines.Add('') }
    }
    $parentDir = Split-Path -Parent $Path
    if ($parentDir -and -not (Test-Path -LiteralPath $parentDir)) {
        $null = New-Item -ItemType Directory -Path $parentDir -Force
    }
    Set-Content -LiteralPath $Path -Value $lines.ToArray() -Encoding UTF8
}

function ConvertTo-CfaBool {
    param([AllowEmptyString()][string]$Value = '')
    return ($Value -in @('true', 'yes', 'on', '1'))
}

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
    param([string]$ConfigRoot = '')

    $defaults = Get-DefaultSafetyPolicy

    # Legacy fallback: policy.json in the AppData config dir.
    try {
        $dirs = Get-CfaAppDirs
        if (Test-Path -LiteralPath $dirs.PolicyFile -ErrorAction SilentlyContinue) {
            $raw = Get-Content -LiteralPath $dirs.PolicyFile -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($prop in $defaults.PSObject.Properties) {
                if ($null -ne $raw.PSObject.Properties[$prop.Name]) {
                    $defaults.($prop.Name) = $raw.($prop.Name)
                }
            }
        }
    } catch {
        # Fallback cleanly to defaults if legacy policy JSON is corrupt
    }

    # Project-root modular INI wins.
    $iniPath = $null
    if ($ConfigRoot -and (Split-Path -Leaf $ConfigRoot) -eq 'config') {
        $iniPath = Join-Path $ConfigRoot 'policy.ini'
    } else {
        $iniPath = Join-Path (Get-CfaConfigRoot -RepoRoot $ConfigRoot) 'policy.ini'
    }
    if (Test-Path -LiteralPath $iniPath) {
        try {
            $sections = Read-CfaIniFile -Path $iniPath
            $policySection = @{}
            if ($sections.ContainsKey('policy')) { $policySection = $sections['policy'] }
            foreach ($prop in $defaults.PSObject.Properties) {
                if ($policySection.ContainsKey($prop.Name)) {
                    if ($prop.Name -eq 'ScanRecursiveMaxDepth') {
                        $parsedDepth = 0
                        if ([int]::TryParse($policySection[$prop.Name], [ref]$parsedDepth)) {
                            $defaults.($prop.Name) = $parsedDepth
                        }
                    } else {
                        $defaults.($prop.Name) = ConvertTo-CfaBool $policySection[$prop.Name]
                    }
                }
            }
        } catch {
            # Fall back to defaults/legacy values on INI parse issues.
        }
    }

    return $defaults
}

function Save-SafetyPolicy {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [psobject]$Policy,
        [string]$ConfigRoot = ''
    )

    $iniPath = $null
    if ($ConfigRoot -and (Split-Path -Leaf $ConfigRoot) -eq 'config') {
        $iniPath = Join-Path $ConfigRoot 'policy.ini'
    } else {
        $iniPath = Join-Path (Get-CfaConfigRoot -RepoRoot $ConfigRoot) 'policy.ini'
    }

    $boolText = {
        param([bool]$Value)
        if ($Value) { return 'true' } else { return 'false' }
    }

    $section = @{}
    foreach ($prop in $Policy.PSObject.Properties) {
        if ($prop.Name -eq 'ScanRecursiveMaxDepth') {
            $section[$prop.Name] = [string]$prop.Value
        } else {
            $section[$prop.Name] = (& $boolText ([bool]$prop.Value))
        }
    }
    Write-CfaIniFile -Path $iniPath -Sections @{ 'policy' = $section }
}

Export-ModuleMember -Function @(
    'Get-CfaConfigRoot',
    'Read-CfaIniFile',
    'Write-CfaIniFile',
    'ConvertTo-CfaBool',
    'Get-CfaAppMeta',
    'Get-CfaAppDirs',
    'Get-DefaultSafetyPolicy',
    'Get-SafetyPolicy',
    'Save-SafetyPolicy'
)
