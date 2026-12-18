# ── 6. Hidden Elevated Worker (minimized separate process, piped progress) ──
# Start-Process is stubbed: this suite must never trigger a real UAC
# prompt (org rule). The stub plays the elevated worker: it reads the
# plan file, writes one progress line and the result JSON the parent
# then merges.
Write-Host '[6] Hidden Elevated Worker' -ForegroundColor Yellow

$script:capturedStart = $null
$script:workerPlanSeen = $null
function Start-Process {
    param([string]$FilePath, [string]$ArgumentList, [string]$Verb, [string]$WindowStyle, [switch]$Wait, [switch]$PassThru)
    $script:capturedStart = @{ FilePath = $FilePath; ArgumentList = $ArgumentList; Verb = $Verb; WindowStyle = $WindowStyle }
    if ($ArgumentList -like '*-ElevatedWorker*') {
        $quoted = [regex]::Matches($ArgumentList, '"([^"]+)"') | ForEach-Object { $_.Groups[1].Value }
        $planPath = $quoted | Where-Object { $_ -like '*cfa-elev-plan-*' } | Select-Object -First 1
        $resultPath = $quoted | Where-Object { $_ -like '*cfa-elev-result-*' } | Select-Object -First 1
        $progressPath = $quoted | Where-Object { $_ -like '*cfa-elev-progress-*' } | Select-Object -First 1
        $script:workerPlanSeen = Get-Content -LiteralPath $planPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($progressPath) {
            [pscustomobject]@{ pct = 0; status = 'Running AddAllowedApps elevated...'; detail = '' } |
                ConvertTo-Json -Compress | Set-Content -LiteralPath $progressPath -Encoding UTF8
        }
        @{ Success = $true; Return = @{ Added = 2; Failed = 0; Errors = @(); BackupFile = $null } } |
            ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $resultPath -Encoding UTF8
        return [pscustomobject]@{ ExitCode = 0; HasExited = $true }
    }
    return [pscustomobject]@{ ExitCode = 0; HasExited = $true }
}

$script:workerCbSeen = @()
$workerCb = {
    param($pct, $status, $detailPath)
    $script:workerCbSeen += "$pct|$status|$detailPath"
}
$workerReturn = Invoke-CfaElevatedWorker -Op 'AddAllowedApps' -Plan @{ Paths = @('C:\a.exe', 'C:\b.exe'); AutoBackupDir = '' } -ProgressCallback $workerCb
Assert-Test -Name 'Hidden worker launches minimized with RunAs' -Condition ($script:capturedStart.WindowStyle -eq 'Minimized' -and $script:capturedStart.Verb -eq 'RunAs')
Assert-Test -Name 'Hidden worker receives the full plan via temp file' -Condition (@($script:workerPlanSeen.Paths).Count -eq 2 -and $script:workerPlanSeen.Paths[0] -eq 'C:\a.exe')
Assert-Test -Name 'Worker progress piped back to parent callback' -Condition (@($script:workerCbSeen) -contains '0|Running AddAllowedApps elevated...|')
Assert-Test -Name 'Hidden worker result merges back to parent' -Condition ([int]$workerReturn.Added -eq 2 -and [int]$workerReturn.Failed -eq 0)

$leftovers = @(Get-ChildItem -LiteralPath ([IO.Path]::GetTempPath()) -Filter 'cfa-elev-*' -ErrorAction SilentlyContinue)
Assert-Test -Name 'Hidden worker temp files cleaned up' -Condition ($leftovers.Count -eq 0)
