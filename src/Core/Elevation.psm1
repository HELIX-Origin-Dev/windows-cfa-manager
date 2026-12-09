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

Export-ModuleMember -Function @(
    'Test-IsAdministrator',
    'Test-DefenderCmdletsAvailable',
    'Get-DefenderEnvironmentStatus',
    'Request-ElevatedRestart'
)
