<#
.SYNOPSIS
    Windows CFA Manager — Compact PowerShell 5.1 & 7+ TUI and CLI for Windows Defender Controlled Folder Access.

.DESCRIPTION
    Manages the Windows Defender Controlled Folder Access (CFA) Allowed Applications whitelist,
    protected folders, recent Defender block events (1123/1124), and JSON snapshots in bulk,
    guarded by a multi-layer Safety Scanner that blocks LOLBins, script interpreters, volatile
    Temp/Downloads paths, network/removable drives, and invalid PE binaries.

.PARAMETER Audit
    Run a headless safety audit of all currently whitelisted CFA applications and print results.

.PARAMETER ScanFolder
    Run a headless recursive safety scan of the specified directory for candidate .exe files.

.PARAMETER Backup
    Create a timestamped JSON snapshot of the current CFA configuration in LocalAppData.

.PARAMETER AutoAllow
    Used with -ScanFolder. Automatically add SAFE executables discovered in -ScanFolder (requires Admin).

.PARAMETER IncludeHighRisk
    Used with -ScanFolder -AutoAllow. Also allow CAUTION/HIGH entries (BLOCKED entries are never auto-allowed).

.PARAMETER RunDefenderScan
    Used with -ScanFolder. Run Windows Defender MpCmdRun custom threat scan on candidate executables.

.PARAMETER WhatIf
    Simulate headless write operations without modifying Windows Defender preferences.

.PARAMETER Json
    Output headless CLI results as formatted JSON.

.PARAMETER NoElevate
    Skip automatic elevation prompt hints (always starts in current privilege context).

.EXAMPLE
    .\app.ps1
    Launches the interactive compact TUI.

.EXAMPLE
    .\app.ps1 -Audit
    Audits every currently whitelisted CFA executable against the Safety Scanner.

.EXAMPLE
    .\app.ps1 -ScanFolder "C:\Program Files\MyApp" -WhatIf
    Scans a folder and displays safety verdicts without changing Defender settings.
#>
[CmdletBinding()]
param(
    [switch]$Audit,
    [string]$ScanFolder = '',
    [switch]$Backup,
    [switch]$AutoAllow,
    [switch]$IncludeHighRisk,
    [switch]$RunDefenderScan,
    [switch]$WhatIf,
    [switch]$Json,
    [switch]$NoElevate,
    [switch]$ElevatedWorker,
    [string]$WorkerOp = '',
    [string]$WorkerPlanFile = '',
    [string]$WorkerResultFile = '',
    [string]$WorkerProgressFile = '',
    [switch]$ElevatedBroker,
    [string]$BrokerDir = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Solid block-element borders need a Unicode-capable output encoding.
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path

# Import modular components in dependency order
$modulePaths = @(
    (Join-Path $scriptRoot 'src\Core\Config.psm1'),
    (Join-Path $scriptRoot 'src\Core\Elevation.psm1'),
    (Join-Path $scriptRoot 'src\Security\SafetyScanner.psm1'),
    (Join-Path $scriptRoot 'src\Core\CfaEngine.psm1'),
    (Join-Path $scriptRoot 'src\UI\Theme.psm1'),
    (Join-Path $scriptRoot 'src\UI\Frame.psm1'),
    (Join-Path $scriptRoot 'src\UI\Controls.psm1'),
    (Join-Path $scriptRoot 'src\UI\Views.psm1')
)

foreach ($mod in $modulePaths) {
    if (-not (Test-Path -LiteralPath $mod)) {
        throw "Required module missing: $mod"
    }
    Import-Module -Name $mod -Force -DisableNameChecking
}

if ($ElevatedBroker) {
    # Resident hidden broker (separate minimized process): hide own
    # console, signal ready, then loop taking ops from cmd.json in the
    # broker dir — each op executes its engine function elevated with
    # progress piped (JSONL) to the parent and the result merged there.
    try {
        if (-not ('HelixWin32.ConsoleWindow' -as [type])) {
            Add-Type -Namespace HelixWin32 -Name ConsoleWindow -MemberDefinition '
        [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
        [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
      '
        }
        $workerHwnd = [HelixWin32.ConsoleWindow]::GetConsoleWindow()
        if ($workerHwnd -ne [IntPtr]::Zero) { $null = [HelixWin32.ConsoleWindow]::ShowWindow($workerHwnd, 0) }
    } catch { }
    $null = New-Item -ItemType Directory -Path $BrokerDir -Force
    Set-Content -LiteralPath (Join-Path $BrokerDir 'broker.pid') -Value $PID -Encoding ASCII
    Set-Content -LiteralPath (Join-Path $BrokerDir 'broker-ready.flag') -Value '' -Encoding ASCII
    $script:CfaInElevatedWorker = $true
    $stopFile = Join-Path $BrokerDir 'broker-stop.flag'
    $cmdFile = Join-Path $BrokerDir 'cmd.json'
    while (-not (Test-Path -LiteralPath $stopFile)) {
        if (Test-Path -LiteralPath $cmdFile) {
            $cmd = $null
            $cmdResultObj = $null
            try {
                $cmd = Get-Content -LiteralPath $cmdFile -Raw -Encoding UTF8 | ConvertFrom-Json
                Remove-Item -LiteralPath $cmdFile -Force -ErrorAction SilentlyContinue
                $brokerPlan = Get-Content -LiteralPath ([string]$cmd.PlanFile) -Raw -Encoding UTF8 | ConvertFrom-Json
                $planPathsRaw = $brokerPlan.Paths
                $planPaths = @($planPathsRaw)
                $planFoldersRaw = $brokerPlan.Folders
                $planFolders = @($planFoldersRaw)
                $brokerProgressPath = [string]$cmd.ProgressFile
                [pscustomobject]@{ pct = 0; status = "Running $($cmd.Op) elevated..."; detail = '' } |
                    ConvertTo-Json -Compress | Set-Content -LiteralPath $brokerProgressPath -Encoding UTF8
                $ret = switch ([string]$cmd.Op) {
                    'AddAllowedApps' { Add-CfaAllowedAppsBulk -Paths $planPaths -AutoBackupDir ([string]$brokerPlan.AutoBackupDir) }
                    'RemoveAllowedApps' { Remove-CfaAllowedAppsBulk -Paths $planPaths -AutoBackupDir ([string]$brokerPlan.AutoBackupDir) }
                    'AddProtectedFolders' { Add-CfaProtectedFoldersBulk -Folders $planFolders }
                    'RemoveProtectedFolders' { Remove-CfaProtectedFoldersBulk -Folders $planFolders }
                    'SetProtectionMode' { Set-CfaProtectionMode -Mode ([string]$brokerPlan.Mode) }
                    'RestoreConfiguration' { Restore-CfaConfiguration -BackupFile ([string]$brokerPlan.BackupFile) -AutoBackupDir ([string]$brokerPlan.AutoBackupDir) }
                    default { throw "unknown broker op '$($cmd.Op)'" }
                }
                if ($null -eq $ret) { $retObj = @{} }
                elseif ($ret -is [int]) { $retObj = @{ Value = $ret } }
                else { $retObj = $ret }
                $cmdResultObj = [pscustomobject]@{ Success = $true; Return = $retObj }
                [pscustomobject]@{ pct = 100; status = 'Worker done'; detail = '' } |
                    ConvertTo-Json -Compress | Add-Content -LiteralPath $brokerProgressPath -Encoding UTF8
            } catch {
                $cmdResultObj = [pscustomobject]@{ Success = $false; Error = $_.Exception.Message }
            }
            if ($null -ne $cmd) {
                try {
                    $tmpResult = ([string]$cmd.ResultFile) + '.tmp'
                    $cmdResultObj | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $tmpResult -Encoding UTF8
                    Move-Item -LiteralPath $tmpResult -Destination ([string]$cmd.ResultFile) -Force
                } catch { }
            }
        }
        Start-Sleep -Milliseconds 200
    }
    exit 0
}

if ($ElevatedWorker) {
    # Hidden elevated worker (separate process): hide own console, run
    # one engine op elevated, pipe progress (JSONL) + result (JSON) back
    # to the parent. The parent session survives untouched.
    try {
        if (-not ('HelixWin32.ConsoleWindow' -as [type])) {
            Add-Type -Namespace HelixWin32 -Name ConsoleWindow -MemberDefinition '
        [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
        [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
      '
        }
        $workerHwnd = [HelixWin32.ConsoleWindow]::GetConsoleWindow()
        if ($workerHwnd -ne [IntPtr]::Zero) { $null = [HelixWin32.ConsoleWindow]::ShowWindow($workerHwnd, 0) }
    } catch { }
    $script:CfaInElevatedWorker = $true
    $workerResultObj = $null
    try {
        if ($WorkerProgressFile) {
            [pscustomobject]@{ pct = 0; status = "Running $WorkerOp elevated..."; detail = '' } |
                ConvertTo-Json -Compress | Set-Content -LiteralPath $WorkerProgressFile -Encoding UTF8
        }
        $workerPlanRaw = Get-Content -LiteralPath $WorkerPlanFile -Raw -Encoding UTF8 | ConvertFrom-Json
        $planPathsRaw = $workerPlanRaw.Paths
        $planPaths = @($planPathsRaw)
        $planFoldersRaw = $workerPlanRaw.Folders
        $planFolders = @($planFoldersRaw)
        $ret = switch ($WorkerOp) {
            'AddAllowedApps' { Add-CfaAllowedAppsBulk -Paths $planPaths -AutoBackupDir ([string]$workerPlanRaw.AutoBackupDir) }
            'RemoveAllowedApps' { Remove-CfaAllowedAppsBulk -Paths $planPaths -AutoBackupDir ([string]$workerPlanRaw.AutoBackupDir) }
            'AddProtectedFolders' { Add-CfaProtectedFoldersBulk -Folders $planFolders }
            'RemoveProtectedFolders' { Remove-CfaProtectedFoldersBulk -Folders $planFolders }
            'SetProtectionMode' { Set-CfaProtectionMode -Mode ([string]$workerPlanRaw.Mode) }
            'RestoreConfiguration' { Restore-CfaConfiguration -BackupFile ([string]$workerPlanRaw.BackupFile) -AutoBackupDir ([string]$workerPlanRaw.AutoBackupDir) }
            default { throw "unknown worker op '$WorkerOp'" }
        }
        if ($null -eq $ret) { $retObj = @{} }
        elseif ($ret -is [int]) { $retObj = @{ Value = $ret } }
        else { $retObj = $ret }
        $workerResultObj = [pscustomobject]@{ Success = $true; Return = $retObj }
        if ($WorkerProgressFile) {
            [pscustomobject]@{ pct = 100; status = 'Worker done'; detail = '' } |
                ConvertTo-Json -Compress | Add-Content -LiteralPath $WorkerProgressFile -Encoding UTF8
        }
    } catch {
        $workerResultObj = [pscustomobject]@{ Success = $false; Error = $_.Exception.Message }
    }
    $workerResultObj | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $WorkerResultFile -Encoding UTF8
    exit $(if ([bool]$workerResultObj.Success) { 0 } else { 1 })
}

$policy = Get-SafetyPolicy
$dirs   = Get-CfaAppDirs
$envStatus = Get-DefenderEnvironmentStatus

# ── Headless CLI Modes ──────────────────────────────────────────────────────
if ($Backup) {
    $snap = Backup-CfaConfiguration -BackupDir $dirs.BackupDir -Label 'cli'
    if ($Json) {
        $snap | ConvertTo-Json -Depth 4
    } else {
        Write-Host "[OK] CFA snapshot saved: $($snap.FilePath)" -ForegroundColor Green
        Write-Host "     Mode: $($snap.ModeLabel) | Allowed Apps: $($snap.AllowedCount) | Protected Folders: $($snap.ProtectedCount)"
    }
    exit 0
}

if ($Audit) {
    $state = Get-CfaState
    if ($state.Error) {
        Write-Error "Could not read Controlled Folder Access state: $($state.Error)"
        exit 1
    }

    $results = New-Object System.Collections.Generic.List[psobject]
    foreach ($appPath in $state.AllowedApps) {
        $v = Test-CfaExecutableSafety -Path $appPath -Policy $policy
        $results.Add($v)
    }

    if ($Json) {
        [pscustomobject]@{
            Mode         = $state.ModeLabel
            TotalAllowed = $state.AllowedCount
            Results      = $results.ToArray()
        } | ConvertTo-Json -Depth 5
    } else {
        Write-Host "Windows CFA Manager — Whitelist Safety Audit" -ForegroundColor Cyan
        Write-Host "CFA Mode: $($state.ModeLabel) | Total Whitelisted: $($state.AllowedCount)" -ForegroundColor Gray
        Write-Host ''
        if ($results.Count -eq 0) {
            Write-Host '  (No allowed applications configured.)' -ForegroundColor DarkGray
        } else {
            foreach ($r in $results) {
                $badge = if (-not $r.Exists) { 'MISSING' } else { $r.RiskLevel }
                $color = Get-RiskColor -RiskLevel $badge
                Write-Host ("  [{0,-7}] " -f $badge) -NoNewline -ForegroundColor $color
                Write-Host $r.Path -ForegroundColor White
                if ($r.SummaryReason -and $r.SummaryReason -ne 'All safety checks passed.') {
                    Write-Host "            $($r.SummaryReason)" -ForegroundColor DarkGray
                }
            }
        }
    }
    exit 0
}

if (-not [string]::IsNullOrWhiteSpace($ScanFolder)) {
    if (-not (Test-Path -LiteralPath $ScanFolder -PathType Container)) {
        Write-Error "Folder not found: $ScanFolder"
        exit 1
    }

    $scanResults = @(Invoke-FolderExecutableScan -DirectoryPath $ScanFolder -MaxDepth $policy.ScanRecursiveMaxDepth -Policy $policy)

    if ($RunDefenderScan -and $envStatus.MpCmdRunPath) {
        foreach ($item in $scanResults) {
            if ($item.RiskLevel -ne 'BLOCKED' -and $item.Exists) {
                $def = Invoke-DefenderThreatScan -Path $item.Path -MpCmdRunPath $envStatus.MpCmdRunPath
                if ($def.Status -eq 'THREAT') {
                    $item.RiskLevel = 'BLOCKED'
                    $item.CanAllow  = $false
                    $item.SummaryReason = "Defender Threat Detected: $($def.Detail)"
                }
            }
        }
    }

    $addedSummary = $null
    if ($AutoAllow) {
        $candidates = @($scanResults | Where-Object {
            if (-not $_.CanAllow) { return $false }
            if ($IncludeHighRisk) { return ($_.RiskLevel -ne 'BLOCKED') }
            return ($_.RiskLevel -eq 'SAFE')
        })

        if ($WhatIf) {
            $addedSummary = [pscustomobject]@{
                Simulated  = $true
                Candidates = @($candidates | ForEach-Object { $_.Path })
            }
        } else {
            if (-not $envStatus.CanMutateCfa) {
                Write-Error 'Administrator privileges and Windows Defender cmdlets are required for -AutoAllow.'
                exit 1
            }
            $backupPath = if ($policy.AutoBackupBeforeChanges) { $dirs.BackupDir } else { '' }
            $addedSummary = Add-CfaAllowedAppsBulk -Paths ($candidates | ForEach-Object { $_.Path }) -AutoBackupDir $backupPath
        }
    }

    if ($Json) {
        [pscustomobject]@{
            Folder  = (Resolve-Path -LiteralPath $ScanFolder).Path
            Count   = $scanResults.Count
            Results = $scanResults
            Applied = $addedSummary
        } | ConvertTo-Json -Depth 5
    } else {
        Write-Host "Windows CFA Manager — Folder Safety Scan" -ForegroundColor Cyan
        Write-Host "Target: $ScanFolder | Found: $($scanResults.Count) executable(s)" -ForegroundColor Gray
        Write-Host ''
        foreach ($r in $scanResults) {
            $color = Get-RiskColor -RiskLevel $r.RiskLevel
            Write-Host ("  [{0,-7}] " -f $r.RiskLevel) -NoNewline -ForegroundColor $color
            Write-Host "$($r.Path)" -ForegroundColor White
            Write-Host "            Sig: $($r.Signature) | $($r.SummaryReason)" -ForegroundColor DarkGray
        }
        if ($null -ne $addedSummary) {
            Write-Host ''
            if ($WhatIf) {
                Write-Host "[WHATIF] Would whitelist $($addedSummary.Candidates.Count) executable(s)." -ForegroundColor Yellow
            } else {
                Write-Host "[OK] Added: $($addedSummary.Added) | Failed: $($addedSummary.Failed)" -ForegroundColor Green
            }
        }
    }
    exit 0
}

# ── Interactive Compact TUI Mode ────────────────────────────────────────────
if (-not [Environment]::UserInteractive -or [Console]::IsOutputRedirected) {
    Write-Warning 'Non-interactive host detected. Use -Audit, -ScanFolder, or -Backup for headless automation.'
    exit 1
}

try {
    $host.UI.RawUI.WindowTitle = 'Windows CFA Manager — HELIX Origin'
} catch {
    # Ignore hosts that restrict WindowTitle changes
}

Start-CfaTuiLoop -EntryScriptPath $MyInvocation.MyCommand.Path
