Set-StrictMode -Version Latest

function Test-IsAdministrator {
    [CmdletBinding()]
    param()

    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Test-DefenderCmdletsAvailable {
    [CmdletBinding()]
    param()

    $getCmd = Get-Command -Name 'Get-MpPreference' -ErrorAction SilentlyContinue
    $addCmd = Get-Command -Name 'Add-MpPreference' -ErrorAction SilentlyContinue
    $remCmd = Get-Command -Name 'Remove-MpPreference' -ErrorAction SilentlyContinue
    return ($null -ne $getCmd -and $null -ne $addCmd -and $null -ne $remCmd)
}

function Get-DefenderEnvironmentStatus {
    [CmdletBinding()]
    param()

    $isAdmin = Test-IsAdministrator
    $hasCmdlets = Test-DefenderCmdletsAvailable
    $serviceRunning = $false
    try {
        $svc = Get-Service -Name 'WinDefend' -ErrorAction SilentlyContinue
        if ($svc -and $svc.Status -eq 'Running') {
            $serviceRunning = $true
        }
    } catch {
        $serviceRunning = $false
    }

    $mpCmdRun = $null
    $candidates = @(
        (Join-Path $env:ProgramFiles 'Windows Defender\MpCmdRun.exe'),
        (Join-Path $env:ProgramData 'Microsoft\Windows Defender\Platform')
    )
    if (Test-Path -LiteralPath $candidates[1]) {
        $latestPlatform = Get-ChildItem -LiteralPath $candidates[1] -Directory -ErrorAction SilentlyContinue |
            Sort-Object Name -Descending | Select-Object -First 1
        if ($latestPlatform) {
            $p = Join-Path $latestPlatform.FullName 'MpCmdRun.exe'
            if (Test-Path -LiteralPath $p) { $mpCmdRun = $p }
        }
    }
    if (-not $mpCmdRun -and (Test-Path -LiteralPath $candidates[0])) {
        $mpCmdRun = $candidates[0]
    }

    return [pscustomobject]@{
        IsAdministrator   = $isAdmin
        HasDefenderCmdlet = $hasCmdlets
        WinDefendRunning  = $serviceRunning
        MpCmdRunPath      = $mpCmdRun
        CanMutateCfa      = ($isAdmin -and $hasCmdlets)
    }
}

function Request-ElevatedRestart {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$EntryScriptPath,
        [string[]]$PassThruArgs = @()
    )

    $shellExe = if ($PSVersionTable.PSEdition -eq 'Core') {
        (Get-Process -Id $PID).Path
    } else {
        Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    }

    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$EntryScriptPath`"")
    if ($PassThruArgs -and $PassThruArgs.Count -gt 0) {
        $argList += $PassThruArgs
    }

    Start-Process -FilePath $shellExe -ArgumentList $argList -Verb RunAs
}

# Hidden elevated worker (org PS TUI standard, DDCM reference): run one
# engine op in a SEPARATE minimized elevated process that hides its own
# console; plan goes out via temp JSON, progress streams back via a
# JSONL temp file (polled here into ProgressCallback), result comes
# back via temp JSON and merges into this parent session untouched.
# Throws when elevation is cancelled or no result comes back.
function Invoke-CfaElevatedWorker {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Op,
        [Parameter(Mandatory = $true)][hashtable]$Plan,
        [scriptblock]$ProgressCallback
    )

    $shellExe = if ($PSVersionTable.PSEdition -eq 'Core') {
        (Get-Process -Id $PID).Path
    } else {
        Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    }
    if (-not $shellExe) { $shellExe = 'powershell.exe' }
    $repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $entryScriptPath = Join-Path $repoRoot 'app.ps1'

    $token = [Guid]::NewGuid().ToString('N')
    $planFile = Join-Path ([IO.Path]::GetTempPath()) "cfa-elev-plan-$token.json"
    $resultFile = Join-Path ([IO.Path]::GetTempPath()) "cfa-elev-result-$token.json"
    $progressFile = Join-Path ([IO.Path]::GetTempPath()) "cfa-elev-progress-$token.jsonl"
    try {
        ($Plan | ConvertTo-Json -Depth 5) | Set-Content -LiteralPath $planFile -Encoding UTF8
        $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$entryScriptPath`"", '-ElevatedWorker', '-WorkerOp', $Op, '-WorkerPlanFile', "`"$planFile`"", '-WorkerResultFile', "`"$resultFile`"", '-WorkerProgressFile', "`"$progressFile`"")
        $proc = Start-Process -FilePath $shellExe -ArgumentList ($argList -join ' ') -Verb RunAs -WindowStyle Minimized -PassThru

        $seenLines = 0
        $drainProgress = {
            if ($ProgressCallback -and (Test-Path -LiteralPath $progressFile)) {
                $lines = @(Get-Content -LiteralPath $progressFile -ErrorAction SilentlyContinue)
                for ($li = $seenLines; $li -lt $lines.Count; $li++) {
                    try {
                        $o = $lines[$li] | ConvertFrom-Json
                        $null = & $ProgressCallback ([int]$o.pct) ([string]$o.status) ([string]$o.detail)
                    } catch { }
                }
                $seenLines = $lines.Count
            }
        }
        while (-not $proc.HasExited) {
            & $drainProgress
            Start-Sleep -Milliseconds 250
            $proc.Refresh()
        }
        & $drainProgress

        if (-not (Test-Path -LiteralPath $resultFile)) {
            throw "elevated worker produced no result (exit $($proc.ExitCode))"
        }
        $res = Get-Content -LiteralPath $resultFile -Raw -Encoding UTF8 | ConvertFrom-Json
        if (-not [bool]$res.Success) { throw [string]$res.Error }
        return $res.Return
    } finally {
        if (Test-Path -LiteralPath $planFile) { Remove-Item -LiteralPath $planFile -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $resultFile) { Remove-Item -LiteralPath $resultFile -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $progressFile) { Remove-Item -LiteralPath $progressFile -Force -ErrorAction SilentlyContinue }
    }
}


Export-ModuleMember -Function @(
    'Test-IsAdministrator',
    'Test-DefenderCmdletsAvailable',
    'Get-DefenderEnvironmentStatus',
    'Request-ElevatedRestart',
    'Invoke-CfaElevatedWorker'
)
