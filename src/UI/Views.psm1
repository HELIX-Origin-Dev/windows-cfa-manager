Set-StrictMode -Version Latest

# Views.psm1 — screen logic on the shared three-pane frame (Frame.psm1).
# View logic, key handling, and flows are preserved from the pre-three-pane
# version; rendering goes through Draw-ThreePane (left actions/list,
# DETAILS & STATUS right, CONSOLE tail below, framed bottom bar).

function Show-PauseMessage {
    param(
        [string]$Message,
        [ConsoleColor]$Color = 'Green'
    )
    Add-TuiConsoleLine -Line $Message
    $null = Draw-ThreePane -Key "pause|$Message" -Title 'Windows CFA Manager' -LeftTitle 'MESSAGE' `
        -LeftLines @('Press any key to continue...') `
        -DetailLines @($Message, '', 'Press any key to continue...') `
        -BottomLeft 'Press any key to continue' -BottomRight 'Message'
    $null = Read-TuiKey
}

function Show-AllowedAppsView {
    [CmdletBinding()]
    param(
        [psobject]$EnvStatus,
        [psobject]$Policy,
        [psobject]$Dirs
    )

    while ($true) {
        $state = Get-CfaState
        $null = Draw-ThreePane -Key 'allowed-audit' -Title 'Allowed Apps — Auditing Whitelist...' `
            -RightText (Get-TuiRightText -EnvStatus $EnvStatus) -LeftTitle 'AUDIT' `
            -LeftLines @('Auditing whitelist...') `
            -DetailLines @("Auditing $($state.AllowedCount) whitelisted executable(s) against Safety Scanner...") `
            -BottomLeft 'Working - please wait' -BottomRight 'Allowed Apps'

        $audited = New-Object System.Collections.Generic.List[psobject]
        foreach ($appPath in $state.AllowedApps) {
            $verdict = Test-CfaExecutableSafety -Path $appPath -Policy $Policy
            $badge = if (-not $verdict.Exists) { 'MISSING' } else { $verdict.RiskLevel }
            $audited.Add([pscustomobject]@{
                Path          = $verdict.Path
                FileName      = $verdict.FileName
                Exists        = $verdict.Exists
                RiskLevel     = $badge
                Signature     = $verdict.Signature
                Publisher     = $verdict.Publisher
                SummaryReason = $verdict.SummaryReason
                CanAllow      = $true
                DefaultSelect = $false
            })
        }
        Add-TuiConsoleLine -Line "Audited $($state.AllowedCount) whitelisted executable(s)"

        $res = Invoke-TuiMultiSelectList `
            -ViewTitle 'Allowed Apps — Bulk Manage & Audit' `
            -EnvStatus $EnvStatus `
            -CfaState $state `
            -Items $audited.ToArray() `
            -PrimaryActionLabel 'Remove Selected' `
            -ExtraHints '[X] Select Missing/Blocked' `
            -CustomKeys @([char]'X') `
            -AllowBlockedSelect `
            -FormatRow {
                param($it)
                return [pscustomobject]@{
                    Badge        = "[$($it.RiskLevel)]"
                    BadgeColor   = Get-RiskColor -RiskLevel $it.RiskLevel
                    Label        = $it.Path
                    TruncateLeft = $true
                    SearchText   = "$($it.RiskLevel) $($it.FileName) $($it.Path) $($it.Publisher)"
                }
            } `
            -FormatDetail {
                param($it)
                return "$($it.FileName) | Sig: $($it.Signature) | $($it.SummaryReason)"
            }

        if ($res.Action -eq 'Back') { return }

        if ($res.Action -eq 'CustomKey' -and $res.Key -eq 'X') {
            $bad = @($audited | Where-Object { $_.RiskLevel -eq 'MISSING' -or $_.RiskLevel -eq 'BLOCKED' })
            if ($bad.Count -eq 0) {
                Show-PauseMessage -Message 'Whitelist is clean! No missing or blocked entries found.' -Color Green
                continue
            }
            if (-not $EnvStatus.CanMutateCfa) {
                Show-PauseMessage -Message "Found $($bad.Count) missing/blocked entries. Run as Administrator to remove them." -Color Yellow
                continue
            }
            if (Read-TuiConfirmation -Prompt "Remove all $($bad.Count) MISSING/BLOCKED entries from CFA whitelist?" -Detail 'An automatic JSON backup will be saved first.') {
                $backupPath = if ($Policy.AutoBackupBeforeChanges) { $Dirs.BackupDir } else { '' }
                $out = Remove-CfaAllowedAppsBulk -Paths ($bad | ForEach-Object { $_.Path }) -AutoBackupDir $backupPath
                Show-PauseMessage -Message "Removed $($out.Removed) stale/risky entries (failed: $($out.Failed))." -Color $(if ($out.Failed -eq 0) { 'Green' } else { 'Yellow' })
            }
            continue
        }

        if ($res.Action -eq 'Confirm') {
            if ($res.Selected.Count -eq 0) {
                Show-PauseMessage -Message 'No items selected. Use Space to select executables to remove.' -Color Yellow
                continue
            }
            if (-not $EnvStatus.CanMutateCfa) {
                Show-PauseMessage -Message 'Administrator privileges are required to modify Controlled Folder Access.' -Color Yellow
                continue
            }
            if (Read-TuiConfirmation -Prompt "Remove $($res.Selected.Count) selected app(s) from CFA whitelist?" -Detail 'An automatic JSON backup will be saved before modifying Defender.') {
                $backupPath = if ($Policy.AutoBackupBeforeChanges) { $Dirs.BackupDir } else { '' }
                $out = Remove-CfaAllowedAppsBulk -Paths ($res.Selected | ForEach-Object { $_.Path }) -AutoBackupDir $backupPath
                Show-PauseMessage -Message "Removed $($out.Removed) app(s) (failed: $($out.Failed))." -Color $(if ($out.Failed -eq 0) { 'Green' } else { 'Yellow' })
            }
        }
    }
}

function Show-FolderScanBulkAddView {
    [CmdletBinding()]
    param(
        [psobject]$EnvStatus,
        [psobject]$Policy,
        [psobject]$Dirs
    )

    $state = Get-CfaState
    $null = Draw-ThreePane -Key 'scan-choose' -Title 'Folder Scan & Safe Bulk Add' `
        -RightText (Get-TuiRightText -EnvStatus $EnvStatus) -LeftTitle 'SCAN SOURCE' `
        -LeftLines @('[1] Open Windows Folder Browser Dialog', '[2] Enter Folder Path Manually', '[Esc] Cancel & Back') `
        -DetailLines @('Choose how to pick the folder to scan for executables:') `
        -BottomLeft '[1] Browse Folder  [2] Type Path  [Esc] Back' -BottomRight 'Folder Scan'

    $targetDir = ''
    while ($true) {
        $k = Read-TuiKey
        if ($k.Key -eq [ConsoleKey]::Escape) { return }
        if ($k.KeyChar -eq '1') {
            $targetDir = Show-FolderPickerDialog -Description 'Select application or game folder to scan for CFA whitelisting'
            break
        }
        if ($k.KeyChar -eq '2') {
            $targetDir = Read-TuiTextInput -Label 'Folder path to scan'
            break
        }
    }

    if (-not $targetDir -or -not (Test-Path -LiteralPath $targetDir -PathType Container)) {
        Show-PauseMessage -Message 'No valid folder selected.' -Color Yellow
        return
    }

    $null = Draw-ThreePane -Key 'folder-scan' -Title 'Scanning Folder...' `
        -RightText (Get-TuiRightText -EnvStatus $EnvStatus) -LeftTitle 'SCAN SOURCE' `
        -LeftLines @('Scanning...', $targetDir) `
        -DetailLines @("Scanning $targetDir (max depth $($Policy.ScanRecursiveMaxDepth))...", 'Checking PE headers, LOLBin rules, Authenticode signatures, and folder ACLs...') `
        -BottomLeft 'Working - please wait' -BottomRight 'Folder Scan'

    $candidates = @(Invoke-FolderExecutableScan -DirectoryPath $targetDir -MaxDepth $Policy.ScanRecursiveMaxDepth -Policy $Policy -AlreadyAllowed $state.AllowedApps)
    Add-TuiConsoleLine -Line "Scanned $targetDir — $($candidates.Count) candidate(s)"
    if ($candidates.Count -eq 0) {
        Show-PauseMessage -Message 'No new un-whitelisted .exe files found in that folder.' -Color Yellow
        return
    }

    while ($true) {
        $res = Invoke-TuiMultiSelectList `
            -ViewTitle "Bulk Add Candidates ($(Split-Path -Leaf $targetDir))" `
            -EnvStatus $EnvStatus `
            -CfaState $state `
            -Items $candidates `
            -PrimaryActionLabel 'Add Selected to CFA' `
            -ExtraHints '[S] Defender Threat Scan' `
            -CustomKeys @([char]'S') `
            -FormatRow {
                param($it)
                $pub = if ($it.Publisher) { " ($($it.Publisher))" } else { '' }
                return [pscustomobject]@{
                    Badge        = "[$($it.RiskLevel)]"
                    BadgeColor   = Get-RiskColor -RiskLevel $it.RiskLevel
                    Label        = "$($it.FileName)$pub — $($it.Path)"
                    TruncateLeft = $false
                    SearchText   = "$($it.RiskLevel) $($it.FileName) $($it.Publisher) $($it.Path)"
                }
            } `
            -FormatDetail {
                param($it)
                return "$($it.RiskLevel) | Sig: $($it.Signature) | $($it.SummaryReason)"
            }

        if ($res.Action -eq 'Back') { return }

        if ($res.Action -eq 'CustomKey' -and $res.Key -eq 'S') {
            $toScan = if ($res.Selected.Count -gt 0) { $res.Selected } elseif ($res.Current) { @($res.Current) } else { @() }
            if ($toScan.Count -eq 0) { continue }
            if (-not $EnvStatus.MpCmdRunPath) {
                Show-PauseMessage -Message 'MpCmdRun.exe not found on this system.' -Color Yellow
                continue
            }
            Add-TuiConsoleLine -Line "Defender threat scan: $($toScan.Count) file(s)..."
            $threats = 0
            foreach ($f in $toScan) {
                $scanRes = Invoke-DefenderThreatScan -FilePath $f.Path -MpCmdRunPath $EnvStatus.MpCmdRunPath
                Add-TuiConsoleLine -Line "[$($scanRes.ExitCode)] $($f.FileName): $($scanRes.Message)"
                if (-not $scanRes.Clean -and $scanRes.ExitCode -eq 2) {
                    $f.RiskLevel = 'BLOCKED'
                    $f.CanAllow = $false
                    $f.DefaultSelect = $false
                    $f.SummaryReason = 'BLOCKED: Windows Defender detected a threat!'
                    $threats++
                }
            }
            Show-PauseMessage -Message "Defender scan finished. Threats flagged: $threats." -Color $(if ($threats -eq 0) { 'Green' } else { 'Red' })
            continue
        }

        if ($res.Action -eq 'Confirm') {
            $safePicked = @($res.Selected | Where-Object { $_.CanAllow })
            if ($safePicked.Count -eq 0) {
                Show-PauseMessage -Message 'No eligible executables selected. Press Space to select.' -Color Yellow
                continue
            }
            if (-not $EnvStatus.CanMutateCfa) {
                Show-PauseMessage -Message 'Administrator privileges are required to add apps to Controlled Folder Access.' -Color Yellow
                continue
            }
            $cautionCnt = (@($safePicked | Where-Object { $_.RiskLevel -ne 'SAFE' })).Count
            $detail = if ($cautionCnt -gt 0) { "Includes $cautionCnt CAUTION/HIGH item(s). Auto-backup enabled: $($Policy.AutoBackupBeforeChanges)." } else { "All $($safePicked.Count) executable(s) passed SAFE verification." }
            if (Read-TuiConfirmation -Prompt "Add $($safePicked.Count) executable(s) to Windows Defender CFA Whitelist?" -Detail $detail) {
                $backupPath = if ($Policy.AutoBackupBeforeChanges) { $Dirs.BackupDir } else { '' }
                $out = Add-CfaAllowedAppsBulk -Paths ($safePicked | ForEach-Object { $_.Path }) -AutoBackupDir $backupPath
                Show-PauseMessage -Message "Added $($out.Added) executable(s) to CFA Whitelist (failed: $($out.Failed))." -Color $(if ($out.Failed -eq 0) { 'Green' } else { 'Yellow' })
                return
            }
        }
    }
}

function Show-RecentBlockedEventsView {
    [CmdletBinding()]
    param(
        [psobject]$EnvStatus,
        [psobject]$Policy,
        [psobject]$Dirs
    )

    $state = Get-CfaState
    $null = Draw-ThreePane -Key 'events-read' -Title 'Recent CFA Blocked Events (1123 / 1124)' `
        -RightText (Get-TuiRightText -EnvStatus $EnvStatus) -LeftTitle 'EVENT LOG' `
        -LeftLines @('Reading event log...') `
        -DetailLines @('Reading Windows Defender Operational Event Log...') `
        -BottomLeft 'Working - please wait' -BottomRight 'Blocked Events'

    $events = @(Get-RecentCfaBlockedEvents -MaxEvents 80)
    $candidates = New-Object System.Collections.Generic.List[psobject]
    foreach ($ev in $events) {
        if ($state.AllowedApps -contains $ev.ProcessPath) { continue }
        $v = Test-CfaExecutableSafety -Path $ev.ProcessPath -Policy $Policy
        $candidates.Add([pscustomobject]@{
            Path          = $v.Path
            FileName      = $v.FileName
            RiskLevel     = $v.RiskLevel
            Signature     = $v.Signature
            CanAllow      = $v.CanAllow
            DefaultSelect = $false
            SummaryReason = "$($ev.Action) @ $($ev.TimeCreated.ToString('MM-dd HH:mm')) | $($v.SummaryReason)"
            TargetPath    = $ev.TargetPath
        })
    }
    Add-TuiConsoleLine -Line "Blocked events read: $($events.Count) total, $($candidates.Count) un-whitelisted"

    if ($candidates.Count -eq 0) {
        Show-PauseMessage -Message 'No recent un-whitelisted CFA block events (ID 1123/1124) found.' -Color Green
        return
    }

    $res = Invoke-TuiMultiSelectList `
        -ViewTitle 'Recent CFA Blocks — Safe Bulk Allow' `
        -EnvStatus $EnvStatus `
        -CfaState $state `
        -Items $candidates.ToArray() `
        -PrimaryActionLabel 'Allow Selected' `
        -FormatRow {
            param($it)
            return [pscustomobject]@{
                Badge        = "[$($it.RiskLevel)]"
                BadgeColor   = Get-RiskColor -RiskLevel $it.RiskLevel
                Label        = "$($it.FileName) — $($it.Path)"
                TruncateLeft = $false
                SearchText   = "$($it.RiskLevel) $($it.FileName) $($it.Path) $($it.TargetPath)"
            }
        } `
        -FormatDetail {
            param($it)
            return $it.SummaryReason
        }

    if ($res.Action -eq 'Confirm' -and $res.Selected.Count -gt 0) {
        if (-not $EnvStatus.CanMutateCfa) {
            Show-PauseMessage -Message 'Run as Administrator to whitelist blocked applications.' -Color Yellow
            return
        }
        $eligible = @($res.Selected | Where-Object { $_.CanAllow })
        if ($eligible.Count -gt 0 -and (Read-TuiConfirmation -Prompt "Whitelist $($eligible.Count) recently blocked app(s)?")) {
            $backupPath = if ($Policy.AutoBackupBeforeChanges) { $Dirs.BackupDir } else { '' }
            $out = Add-CfaAllowedAppsBulk -Paths ($eligible | ForEach-Object { $_.Path }) -AutoBackupDir $backupPath
            Show-PauseMessage -Message "Whitelisted $($out.Added) app(s) (failed: $($out.Failed))." -Color Green
        }
    }
}

function Show-ProtectedFoldersView {
    [CmdletBinding()]
    param([psobject]$EnvStatus)

    while ($true) {
        $state = Get-CfaState
        $items = @($state.ProtectedFolders | ForEach-Object {
            $exists = Test-Path -LiteralPath $_ -PathType Container
            [pscustomobject]@{
                Path          = $_
                Exists        = $exists
                RiskLevel     = if ($exists) { 'SAFE' } else { 'MISSING' }
                CanAllow      = $true
                DefaultSelect = $false
                SummaryReason = if ($exists) { 'Protected custom folder (exists)' } else { 'Folder no longer exists on disk' }
            }
        })

        $res = Invoke-TuiMultiSelectList `
            -ViewTitle 'Protected Folders Manager' `
            -EnvStatus $EnvStatus `
            -CfaState $state `
            -Items $items `
            -PrimaryActionLabel 'Remove Selected' `
            -ExtraHints '[P] Add Folder' `
            -CustomKeys @([char]'P') `
            -AllowBlockedSelect `
            -FormatRow {
                param($it)
                return [pscustomobject]@{
                    Badge        = if ($it.Exists) { '[ACTIVE]' } else { '[MISSING]' }
                    BadgeColor   = if ($it.Exists) { 'Green' } else { 'Red' }
                    Label        = $it.Path
                    TruncateLeft = $true
                    SearchText   = $it.Path
                }
            } `
            -FormatDetail { param($it) return $it.SummaryReason }

        if ($res.Action -eq 'Back') { return }

        if ($res.Action -eq 'CustomKey' -and $res.Key -eq 'P') {
            if (-not $EnvStatus.CanMutateCfa) {
                Show-PauseMessage -Message 'Run as Administrator to add protected folders.' -Color Yellow
                continue
            }
            $dir = Show-FolderPickerDialog -Description 'Select a folder to protect with Controlled Folder Access'
            if (-not $dir) { $dir = Read-TuiTextInput -Label 'Folder path to protect' }
            if ($dir -and (Test-Path -LiteralPath $dir -PathType Container)) {
                $null = Add-CfaProtectedFoldersBulk -Folders @($dir)
                Show-PauseMessage -Message "Added protected folder: $dir" -Color Green
            }
            continue
        }

        if ($res.Action -eq 'Confirm' -and $res.Selected.Count -gt 0) {
            if (-not $EnvStatus.CanMutateCfa) {
                Show-PauseMessage -Message 'Run as Administrator to remove protected folders.' -Color Yellow
                continue
            }
            if (Read-TuiConfirmation -Prompt "Remove $($res.Selected.Count) custom protected folder(s)?") {
                $n = Remove-CfaProtectedFoldersBulk -Folders ($res.Selected | ForEach-Object { $_.Path })
                Show-PauseMessage -Message "Removed $n protected folder(s)." -Color Green
            }
        }
    }
}

function Show-BackupsView {
    [CmdletBinding()]
    param(
        [psobject]$EnvStatus,
        [psobject]$Dirs
    )

    while ($true) {
        $state = Get-CfaState
        $backups = @(Get-CfaBackups -BackupDir $Dirs.BackupDir)

        $res = Invoke-TuiMultiSelectList `
            -ViewTitle 'Backups & Snapshot Restore' `
            -EnvStatus $EnvStatus `
            -CfaState $state `
            -Items $backups `
            -PrimaryActionLabel 'Restore Highlighted' `
            -ExtraHints '[C] Create Backup' `
            -CustomKeys @([char]'C') `
            -AllowBlockedSelect `
            -FormatRow {
                param($it)
                return [pscustomobject]@{
                    Badge        = "[$($it.AllowedCount) apps]"
                    BadgeColor   = 'Cyan'
                    Label        = "$($it.FileName) ($($it.ModeLabel))"
                    TruncateLeft = $false
                    SearchText   = "$($it.FileName) $($it.Label)"
                }
            } `
            -FormatDetail {
                param($it)
                return "Created: $($it.CreatedAt) | Allowed: $($it.AllowedCount) | Protected Folders: $($it.ProtectedCount)"
            }

        if ($res.Action -eq 'Back') { return }

        if ($res.Action -eq 'CustomKey' -and $res.Key -eq 'C') {
            $lbl = Read-TuiTextInput -Label 'Backup label' -DefaultValue 'manual'
            $b = Backup-CfaConfiguration -BackupDir $Dirs.BackupDir -Label $lbl
            Show-PauseMessage -Message "Saved snapshot: $($b.FileName) ($($b.AllowedCount) apps)." -Color Green
            continue
        }

        if ($res.Action -eq 'Confirm' -and $res.Current) {
            if (-not $EnvStatus.CanMutateCfa) {
                Show-PauseMessage -Message 'Run as Administrator to restore a CFA backup.' -Color Yellow
                continue
            }
            $b = $res.Current
            if (Read-TuiConfirmation -Prompt "Restore whitelist from $($b.FileName)?" -Detail 'A pre-restore snapshot will be created automatically.') {
                $r = Restore-CfaConfiguration -BackupFile $b.FilePath -AutoBackupDir $Dirs.BackupDir
                Show-PauseMessage -Message "Restored! Added $($r.Added), removed $($r.Removed) entries." -Color Green
            }
        }
    }
}

function Show-SafetyPolicyView {
    [CmdletBinding()]
    param(
        [psobject]$EnvStatus,
        [psobject]$Policy
    )

    $toggles = @(
        @{ Key = 'BlockLolbins';             Label = 'Hard-block LOLBins & script interpreters (cmd, powershell, python, etc.)' },
        @{ Key = 'BlockTempAndDownloads';    Label = 'Hard-block Temp, Downloads, and Recycle Bin executables' },
        @{ Key = 'BlockNetworkAndRemovable'; Label = 'Hard-block UNC network paths and removable USB drives' },
        @{ Key = 'RequirePeHeader';          Label = 'Verify valid PE executable MZ header bytes' },
        @{ Key = 'ExcludeUpdaterNames';      Label = 'Flag installers, uninstallers, updaters & crash handlers as HIGH risk' },
        @{ Key = 'FlagUnsignedAsHighRisk';   Label = 'Elevate unsigned executables from CAUTION to HIGH risk' },
        @{ Key = 'FlagWritableParentDir';    Label = 'Flag executables inside world-writable directories' },
        @{ Key = 'AutoBackupBeforeChanges';  Label = 'Auto-create JSON backup before every bulk add/remove' }
    )

    while ($true) {
        $state = Get-CfaState
        $leftLines = @()
        for ($i = 0; $i -lt $toggles.Count; $i++) {
            $t = $toggles[$i]
            $val = [bool]$Policy.($t.Key)
            $tag = if ($val) { '[ON ]' } else { '[OFF]' }
            $leftLines += "[$($i + 1)] $tag $($t.Label)"
        }
        $detailLines = @(
            'CFA Protection Mode (Requires Admin):',
            '[E] Enable (Block)    [A] Audit Only    [D] Disable'
        )
        $null = Draw-ThreePane -Key 'policy' -Title 'Safety Policy & CFA Protection Mode' `
            -RightText (Get-TuiRightText -EnvStatus $EnvStatus) -LeftTitle 'SAFETY POLICY' `
            -LeftLines $leftLines -DetailLines $detailLines `
            -BottomLeft '[1-8] Toggle Safety Rule  [E/A/D] Set CFA Mode  [Esc] Save & Back' -BottomRight 'Safety Policy'

        $k = Read-TuiKey
        if ($k.Key -eq [ConsoleKey]::Escape) {
            Save-SafetyPolicy -Policy $Policy
            return
        }
        if ($k.KeyChar -ge '1' -and $k.KeyChar -le '8') {
            $idx = [int][string]$k.KeyChar - 1
            $key = $toggles[$idx].Key
            $Policy.$key = -not [bool]$Policy.$key
            Save-SafetyPolicy -Policy $Policy
            continue
        }
        $ch = [char]::ToUpperInvariant($k.KeyChar)
        if ($ch -in @([char]'E', [char]'A', [char]'D')) {
            if (-not $EnvStatus.CanMutateCfa) {
                Show-PauseMessage -Message 'Run as Administrator to change Controlled Folder Access mode.' -Color Yellow
                continue
            }
            $modeMap = @{ 'E' = 'Enabled'; 'A' = 'AuditMode'; 'D' = 'Disabled' }
            $targetMode = $modeMap[[string]$ch]
            if (Read-TuiConfirmation -Prompt "Switch Controlled Folder Access mode to '$targetMode'?") {
                Set-CfaProtectionMode -Mode $targetMode
                Show-PauseMessage -Message "Controlled Folder Access set to $targetMode." -Color Green
            }
        }
    }
}

function Start-CfaTuiLoop {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$EntryScriptPath
    )

    $dirs = Get-CfaAppDirs
    $policy = Get-SafetyPolicy
    $g = Get-TuiGlyphs

    $appTitle = 'WINDOWS CFA MANAGER'
    try {
        $repoDir = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
        $versionFile = Join-Path $repoDir 'VERSION'
        if (Test-Path -LiteralPath $versionFile) {
            $versionText = (Get-Content -LiteralPath $versionFile -Raw).Trim()
            if ($versionText) { $appTitle = "WINDOWS CFA MANAGER v$versionText" }
        }
    } catch { }

    $menuItems = @(
        @{ Key = '1'; Title = 'Allowed Apps — Bulk Manage & Safety Audit'; Desc = 'Inspect, filter, audit stale/risky entries, and bulk-remove' },
        @{ Key = '2'; Title = 'Folder Scan — Safe Bulk Add';               Desc = 'Scan any folder with LOLBin, PE, Signature & Defender checks' },
        @{ Key = '3'; Title = 'Recent CFA Blocked Events (1123 / 1124)';   Desc = 'Review Defender blocks and safely bulk-allow legitimate apps' },
        @{ Key = '4'; Title = 'Protected Folders Manager';                 Desc = 'View, add, or remove custom CFA protected directories' },
        @{ Key = '5'; Title = 'Backups & Snapshot Restore';                Desc = 'Create JSON backups or roll back whitelist changes' },
        @{ Key = '6'; Title = 'Safety Policy & CFA Protection Mode';       Desc = 'Configure scanner rules and switch Block / Audit / Disabled' }
    )

    try { [Console]::CursorVisible = $false } catch { }
    $cursor = 0
    try {
        while ($true) {
            $envStatus = Get-DefenderEnvironmentStatus
            $state = Get-CfaState

            $privValue = if ($envStatus.IsAdministrator) { 'Administrator' } else { 'Standard (read-only)' }
            $detailLines = @(
                "CFA Mode: $($state.ModeLabel)",
                "Allowed Apps: $($state.AllowedCount)",
                "Protected Folders: $($state.ProtectedCount)",
                "Privilege: $privValue",
                "PowerShell: PS $($PSVersionTable.PSVersion.Major).$($PSVersionTable.PSVersion.Minor)",
                '',
                'NOTES:'
            )
            if ($state.Error) {
                $detailLines += "Could not read Defender prefs: $($state.Error)"
            } elseif (-not $envStatus.IsAdministrator) {
                $detailLines += 'Running in READ-ONLY mode.'
                $detailLines += 'Press [E] to relaunch elevated.'
            } else {
                $detailLines += 'Running as Administrator.'
                $detailLines += 'All actions available.'
            }

            $leftLines = @()
            for ($i = 0; $i -lt $menuItems.Count; $i++) {
                $mark = if ($i -eq $cursor) { [string]$g.Ptr } else { ' ' }
                $leftLines += "$mark [$($menuItems[$i].Key)] $($menuItems[$i].Title)"
            }
            $leftLines += ''
            $leftLines += $menuItems[$cursor].Desc

            $elevHint = if (-not $envStatus.IsAdministrator) { '[E] Elevate Admin  ' } else { '' }
            $null = Draw-ThreePane -Key 'dashboard' -Title "$appTitle - Dashboard" `
                -RightText (Get-TuiRightText -EnvStatus $envStatus) -LeftTitle 'ACTIONS' `
                -LeftLines $leftLines -DetailLines $detailLines `
                -BottomLeft "[Up/Dn] Navigate  [Enter / 1-6] Open  $elevHint[R] Refresh  [Q] Quit" -BottomRight 'Dashboard'

            $k = Read-TuiKey
            $selectedKey = ''
            switch ($k.Key) {
                ([ConsoleKey]::UpArrow)   { $cursor = if ($cursor -gt 0) { $cursor - 1 } else { $menuItems.Count - 1 } }
                ([ConsoleKey]::DownArrow) { $cursor = ($cursor + 1) % $menuItems.Count }
                ([ConsoleKey]::Enter)     { $selectedKey = $menuItems[$cursor].Key }
                ([ConsoleKey]::Q)         { Clear-Host; return }
                ([ConsoleKey]::Escape)    { Clear-Host; return }
                ([ConsoleKey]::R)         { continue }
                ([ConsoleKey]::E)         {
                    if (-not $envStatus.IsAdministrator) {
                        try {
                            Request-ElevatedRestart -EntryScriptPath $EntryScriptPath
                            return
                        } catch {
                            Show-PauseMessage -Message "Elevation cancelled or failed: $($_.Exception.Message)" -Color Yellow
                        }
                    }
                }
                default {
                    if ($k.KeyChar -ge '1' -and $k.KeyChar -le '6') {
                        $selectedKey = [string]$k.KeyChar
                        $cursor = [int]$selectedKey - 1
                    }
                }
            }

            switch ($selectedKey) {
                '1' { Show-AllowedAppsView -EnvStatus $envStatus -Policy $policy -Dirs $dirs }
                '2' { Show-FolderScanBulkAddView -EnvStatus $envStatus -Policy $policy -Dirs $dirs }
                '3' { Show-RecentBlockedEventsView -EnvStatus $envStatus -Policy $policy -Dirs $dirs }
                '4' { Show-ProtectedFoldersView -EnvStatus $envStatus }
                '5' { Show-BackupsView -EnvStatus $envStatus -Dirs $dirs }
                '6' { Show-SafetyPolicyView -EnvStatus $envStatus -Policy $policy }
            }
            if ($selectedKey) { Reset-TuiFrame }
        }
    } catch {
        $errText = ($_ | Out-String)
        $logPath = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'logs\cfa-manager-tui.log'
        try {
            $null = New-Item -ItemType Directory -Path (Split-Path -Parent $logPath) -Force
            $nl = [Environment]::NewLine
            ('[' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ']' + $nl + $errText + $nl + '---' + $nl) | Out-File -LiteralPath $logPath -Append -Encoding utf8
        } catch { }
        try { [Console]::CursorVisible = $true } catch { }
        Clear-Host
        Write-Host 'Windows CFA Manager — crashed. Error:' -ForegroundColor Red
        Write-Host $errText -ForegroundColor Yellow
        Write-Host "Full error logged to: $logPath" -ForegroundColor Gray
        Write-Host 'Press any key to exit...'
        try { $null = [Console]::ReadKey($true) } catch { }
        exit 1
    } finally {
        try { [Console]::CursorVisible = $true } catch { }
    }
}

Export-ModuleMember -Function @('Start-CfaTuiLoop')
