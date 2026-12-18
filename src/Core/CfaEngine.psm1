Set-StrictMode -Version Latest

function Get-CfaState {
    <#
    .SYNOPSIS
      Reads current Windows Defender Controlled Folder Access mode, allowed apps, and protected folders.
    #>
    [CmdletBinding()]
    param()

    $modeCode = -1
    $modeLabel = 'Unknown'
    $allowed = @()
    $folders = @()
    $errorMsg = $null

    try {
        $pref = Get-MpPreference -ErrorAction Stop
        $modeCode = [int]$pref.EnableControlledFolderAccess
        switch ($modeCode) {
            0 { $modeLabel = 'Disabled' }
            1 { $modeLabel = 'Enabled (Block)' }
            2 { $modeLabel = 'Audit Only' }
            3 { $modeLabel = 'Block Disk Modification' }
            4 { $modeLabel = 'Audit Disk Modification' }
            default { $modeLabel = "Mode $modeCode" }
        }
        if ($pref.ControlledFolderAccessAllowedApplications) {
            $allowed = @($pref.ControlledFolderAccessAllowedApplications | Where-Object { $_ } | Sort-Object -Unique)
        }
        if ($pref.ControlledFolderAccessProtectedFolders) {
            $folders = @($pref.ControlledFolderAccessProtectedFolders | Where-Object { $_ } | Sort-Object -Unique)
        }
    } catch {
        $errorMsg = $_.Exception.Message
    }

    return [pscustomobject]@{
        ModeCode          = $modeCode
        ModeLabel         = $modeLabel
        AllowedApps       = $allowed
        ProtectedFolders  = $folders
        AllowedCount      = $allowed.Count
        ProtectedCount    = $folders.Count
        Error             = $errorMsg
    }
}

function Backup-CfaConfiguration {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$BackupDir,
        [string]$Label = 'manual'
    )

    if (-not (Test-Path -LiteralPath $BackupDir)) {
        $null = New-Item -ItemType Directory -Path $BackupDir -Force
    }

    $state = Get-CfaState
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $safeLabel = ($Label -replace '[^A-Za-z0-9_-]', '-').Trim('-')
    if (-not $safeLabel) { $safeLabel = 'snapshot' }

    $file = Join-Path $BackupDir "cfa-backup-$stamp-$safeLabel.json"
    $payload = [pscustomobject]@{
        schemaVersion    = 1
        createdAt        = (Get-Date).ToString('o')
        label            = $safeLabel
        modeCode         = $state.ModeCode
        modeLabel        = $state.ModeLabel
        allowedApps      = @($state.AllowedApps)
        protectedFolders = @($state.ProtectedFolders)
    }

    $payload | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $file -Encoding UTF8
    return [pscustomobject]@{
        FilePath       = $file
        FileName       = [System.IO.Path]::GetFileName($file)
        ModeLabel      = $state.ModeLabel
        AllowedCount   = $state.AllowedCount
        ProtectedCount = $state.ProtectedCount
    }
}

function Get-CfaBackups {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$BackupDir
    )

    if (-not (Test-Path -LiteralPath $BackupDir)) { return @() }
    $items = New-Object System.Collections.Generic.List[psobject]

    foreach ($f in (Get-ChildItem -LiteralPath $BackupDir -Filter 'cfa-backup-*.json' -File | Sort-Object LastWriteTime -Descending)) {
        try {
            $data = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $items.Add([pscustomobject]@{
                FilePath       = $f.FullName
                FileName       = $f.Name
                CreatedAt      = $data.createdAt
                Label          = $data.label
                ModeLabel      = $data.modeLabel
                AllowedCount   = @($data.allowedApps).Count
                ProtectedCount = @($data.protectedFolders).Count
                AllowedApps    = @($data.allowedApps)
                ProtectedFolders = @($data.protectedFolders)
            })
        } catch {
            # ignore corrupt backup file
        }
    }
    return @($items)
}

function Add-CfaAllowedAppsBulk {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Paths,
        [string]$AutoBackupDir = '',
        [switch]$WhatIfMode
    )

    $inElevatedWorker = $false
    try { $inElevatedWorker = [bool]$script:CfaInElevatedWorker } catch { }
    if (-not $inElevatedWorker -and -not $WhatIfMode -and -not (Test-IsAdministrator)) {
        return Invoke-CfaElevatedWorker -Op 'AddAllowedApps' -Plan @{ Paths = @($Paths); AutoBackupDir = [string]$AutoBackupDir }
    }

    $unique = @($Paths | Where-Object { $_ } | ForEach-Object { $_.Trim() } | Sort-Object -Unique)
    if ($unique.Count -eq 0) {
        return [pscustomobject]@{ Added = 0; Failed = 0; Errors = @(); BackupFile = $null }
    }

    $backupFile = $null
    if (-not $WhatIfMode -and $AutoBackupDir) {
        try {
            $b = Backup-CfaConfiguration -BackupDir $AutoBackupDir -Label 'pre-add'
            $backupFile = $b.FilePath
        } catch {
            # non-fatal
        }
    }

    $added = 0
    $failed = 0
    $errors = New-Object System.Collections.Generic.List[string]

    if ($WhatIfMode) {
        return [pscustomobject]@{ Added = $unique.Count; Failed = 0; Errors = @(); BackupFile = $null; DryRun = $true }
    }

    # Try batch Add-MpPreference first; fall back to per-item if one entry causes a partial failure
    try {
        Add-MpPreference -ControlledFolderAccessAllowedApplications $unique -ErrorAction Stop
        $added = $unique.Count
    } catch {
        foreach ($p in $unique) {
            try {
                Add-MpPreference -ControlledFolderAccessAllowedApplications $p -ErrorAction Stop
                $added++
            } catch {
                $failed++
                $errors.Add("$p : $($_.Exception.Message)")
            }
        }
    }

    return [pscustomobject]@{
        Added      = $added
        Failed     = $failed
        Errors     = $errors.ToArray()
        BackupFile = $backupFile
        DryRun     = $false
    }
}

function Remove-CfaAllowedAppsBulk {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Paths,
        [string]$AutoBackupDir = '',
        [switch]$WhatIfMode
    )

    $inElevatedWorker = $false
    try { $inElevatedWorker = [bool]$script:CfaInElevatedWorker } catch { }
    if (-not $inElevatedWorker -and -not $WhatIfMode -and -not (Test-IsAdministrator)) {
        return Invoke-CfaElevatedWorker -Op 'RemoveAllowedApps' -Plan @{ Paths = @($Paths); AutoBackupDir = [string]$AutoBackupDir }
    }

    $unique = @($Paths | Where-Object { $_ } | ForEach-Object { $_.Trim() } | Sort-Object -Unique)
    if ($unique.Count -eq 0) {
        return [pscustomobject]@{ Removed = 0; Failed = 0; Errors = @(); BackupFile = $null }
    }

    $backupFile = $null
    if (-not $WhatIfMode -and $AutoBackupDir) {
        try {
            $b = Backup-CfaConfiguration -BackupDir $AutoBackupDir -Label 'pre-remove'
            $backupFile = $b.FilePath
        } catch {
            # non-fatal
        }
    }

    if ($WhatIfMode) {
        return [pscustomobject]@{ Removed = $unique.Count; Failed = 0; Errors = @(); BackupFile = $null; DryRun = $true }
    }

    $removed = 0
    $failed = 0
    $errors = New-Object System.Collections.Generic.List[string]

    try {
        Remove-MpPreference -ControlledFolderAccessAllowedApplications $unique -ErrorAction Stop
        $removed = $unique.Count
    } catch {
        foreach ($p in $unique) {
            try {
                Remove-MpPreference -ControlledFolderAccessAllowedApplications $p -ErrorAction Stop
                $removed++
            } catch {
                $failed++
                $errors.Add("$p : $($_.Exception.Message)")
            }
        }
    }

    return [pscustomobject]@{
        Removed    = $removed
        Failed     = $failed
        Errors     = $errors.ToArray()
        BackupFile = $backupFile
        DryRun     = $false
    }
}

function Add-CfaProtectedFoldersBulk {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Folders
    )
    $inElevatedWorker = $false
    try { $inElevatedWorker = [bool]$script:CfaInElevatedWorker } catch { }
    if (-not $inElevatedWorker -and -not (Test-IsAdministrator)) {
        $workerRes = Invoke-CfaElevatedWorker -Op 'AddProtectedFolders' -Plan @{ Folders = @($Folders) }
        return [int]$workerRes.Value
    }
    $valid = @($Folders | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Container) } | Sort-Object -Unique)
    if ($valid.Count -eq 0) { return 0 }
    Add-MpPreference -ControlledFolderAccessProtectedFolders $valid -ErrorAction Stop
    return $valid.Count
}

function Remove-CfaProtectedFoldersBulk {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Folders
    )
    $inElevatedWorker = $false
    try { $inElevatedWorker = [bool]$script:CfaInElevatedWorker } catch { }
    if (-not $inElevatedWorker -and -not (Test-IsAdministrator)) {
        $workerRes = Invoke-CfaElevatedWorker -Op 'RemoveProtectedFolders' -Plan @{ Folders = @($Folders) }
        return [int]$workerRes.Value
    }
    $unique = @($Folders | Where-Object { $_ } | Sort-Object -Unique)
    if ($unique.Count -eq 0) { return 0 }
    Remove-MpPreference -ControlledFolderAccessProtectedFolders $unique -ErrorAction Stop
    return $unique.Count
}

function Set-CfaProtectionMode {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('Enabled', 'AuditMode', 'Disabled')]
        [string]$Mode
    )
    $inElevatedWorker = $false
    try { $inElevatedWorker = [bool]$script:CfaInElevatedWorker } catch { }
    if (-not $inElevatedWorker -and -not (Test-IsAdministrator)) {
        $null = Invoke-CfaElevatedWorker -Op 'SetProtectionMode' -Plan @{ Mode = [string]$Mode }
        return
    }
    Set-MpPreference -EnableControlledFolderAccess $Mode -ErrorAction Stop
}

function Restore-CfaConfiguration {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$BackupFile,
        [string]$AutoBackupDir = ''
    )

    $inElevatedWorker = $false
    try { $inElevatedWorker = [bool]$script:CfaInElevatedWorker } catch { }
    if (-not $inElevatedWorker -and -not (Test-IsAdministrator)) {
        return Invoke-CfaElevatedWorker -Op 'RestoreConfiguration' -Plan @{ BackupFile = [string]$BackupFile; AutoBackupDir = [string]$AutoBackupDir }
    }
    $data = Get-Content -LiteralPath $BackupFile -Raw -Encoding UTF8 | ConvertFrom-Json
    $targetApps = @($data.allowedApps | Where-Object { $_ })

    if ($AutoBackupDir) {
        $null = Backup-CfaConfiguration -BackupDir $AutoBackupDir -Label 'pre-restore'
    }

    $current = Get-CfaState
    $toRemove = @($current.AllowedApps | Where-Object { $targetApps -notcontains $_ })
    $toAdd    = @($targetApps | Where-Object { $current.AllowedApps -notcontains $_ })

    $remCount = 0
    $addCount = 0
    if ($toRemove.Count -gt 0) {
        $r = Remove-CfaAllowedAppsBulk -Paths $toRemove
        $remCount = $r.Removed
    }
    if ($toAdd.Count -gt 0) {
        $a = Add-CfaAllowedAppsBulk -Paths $toAdd
        $addCount = $a.Added
    }

    return [pscustomobject]@{
        Added   = $addCount
        Removed = $remCount
    }
}

function Get-RecentCfaBlockedEvents {
    <#
    .SYNOPSIS
      Reads Windows Defender Operational Event Log for recent Controlled Folder Access blocks (ID 1123 = Block, 1124 = Audit).
    #>
    [CmdletBinding()]
    param(
        [int]$MaxEvents = 60
    )

    $items = New-Object System.Collections.Generic.List[psobject]
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

    try {
        $events = Get-WinEvent -FilterHashtable @{
            LogName = 'Microsoft-Windows-Windows Defender/Operational'
            Id      = @(1123, 1124)
        } -MaxEvents $MaxEvents -ErrorAction Stop

        foreach ($ev in $events) {
            $msg = [string]$ev.Message
            $procMatch = [regex]::Match($msg, 'Process Name:\s*(.+)')
            $pathMatch = [regex]::Match($msg, 'Path:\s*(.+)')
            if (-not $procMatch.Success) { continue }

            $rawProc = $procMatch.Groups[1].Value.Trim()
            # Convert \Device\HarddiskVolumeX\... if encountered, otherwise keep standard path
            $cleanProc = $rawProc
            if ($cleanProc -match '^\\Device\\HarddiskVolume\d+\\(.+)$') {
                $rel = $Matches[1]
                foreach ($drv in @('C:', 'D:', 'E:', 'F:')) {
                    $cand = "$drv\$rel"
                    if (Test-Path -LiteralPath $cand -PathType Leaf) {
                        $cleanProc = $cand
                        break
                    }
                }
            }

            if (-not $seen.Add($cleanProc)) { continue }

            $items.Add([pscustomobject]@{
                TimeCreated = $ev.TimeCreated
                EventId     = $ev.Id
                Action      = if ($ev.Id -eq 1123) { 'Blocked' } else { 'Audited' }
                ProcessPath = $cleanProc
                TargetPath  = if ($pathMatch.Success) { $pathMatch.Groups[1].Value.Trim() } else { '' }
            })
        }
    } catch {
        # No events or Defender log unavailable
    }

    return @($items)
}

Export-ModuleMember -Function @(
    'Get-CfaState',
    'Backup-CfaConfiguration',
    'Get-CfaBackups',
    'Add-CfaAllowedAppsBulk',
    'Remove-CfaAllowedAppsBulk',
    'Add-CfaProtectedFoldersBulk',
    'Remove-CfaProtectedFoldersBulk',
    'Set-CfaProtectionMode',
    'Restore-CfaConfiguration',
    'Get-RecentCfaBlockedEvents'
)
