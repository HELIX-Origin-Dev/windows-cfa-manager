Set-StrictMode -Version Latest

function Show-PauseMessage {
    param(
        [string]$Message,
        [ConsoleColor]$Color = 'Green'
    )
    Write-Host ''
    Write-Host "  $Message" -ForegroundColor $Color
    Write-Host '  Press any key to continue...' -ForegroundColor DarkGray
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
        Write-TuiHeader -ViewTitle 'Allowed Apps — Auditing Whitelist...' -EnvStatus $EnvStatus -CfaState $state
        Write-Host ''
        Write-Host "  Auditing $($state.AllowedCount) whitelisted executable(s) against Safety Scanner..." -ForegroundColor Cyan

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
    Write-TuiHeader -ViewTitle 'Folder Scan & Safe Bulk Add' -EnvStatus $EnvStatus -CfaState $state
    Write-Host ''
    Write-Host '  Choose how to pick the folder to scan for executables:' -ForegroundColor White
    Write-Host '    [1] Open Windows Folder Browser Dialog' -ForegroundColor Cyan
    Write-Host '    [2] Enter Folder Path Manually' -ForegroundColor Cyan
    Write-Host '    [Esc] Cancel & Back' -ForegroundColor DarkGray
    Write-Host ''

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

    Write-TuiHeader -ViewTitle 'Scanning Folder...' -EnvStatus $EnvStatus -CfaState $state
    Write-Host ''
    Write-Host "  Scanning $targetDir (max depth $($Policy.ScanRecursiveMaxDepth))..." -ForegroundColor Cyan
    Write-Host '  Checking PE headers, LOLBin rules, Authenticode signatures, and folder ACLs...' -ForegroundColor DarkGray

    $candidates = @(Invoke-FolderExecutableScan -DirectoryPath $targetDir -MaxDepth $Policy.ScanRecursiveMaxDepth -Policy $Policy -AlreadyAllowed $state.AllowedApps)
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
            Write-Host ''
            Write-Host "  Running Windows Defender threat scan on $($toScan.Count) file(s)..." -ForegroundColor Cyan
            $threats = 0
            foreach ($f in $toScan) {
                $scanRes = Invoke-DefenderThreatScan -FilePath $f.Path -MpCmdRunPath $EnvStatus.MpCmdRunPath
                $col = if ($scanRes.Clean) { 'Green' } else { 'Red' }
                Write-Host "    [$($scanRes.ExitCode)] $($f.FileName): $($scanRes.Message)" -ForegroundColor $col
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
    Write-TuiHeader -ViewTitle 'Recent CFA Blocked Events (1123 / 1124)' -EnvStatus $EnvStatus -CfaState $state
    Write-Host ''
    Write-Host '  Reading Windows Defender Operational Event Log...' -ForegroundColor Cyan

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
        Write-TuiHeader -ViewTitle 'Safety Policy & CFA Protection Mode' -EnvStatus $EnvStatus -CfaState $state
        Write-Host ''
        for ($i = 0; $i -lt $toggles.Count; $i++) {
            $t = $toggles[$i]
            $val = [bool]$Policy.($t.Key)
            $tag = if ($val) { '[ON ]' } else { '[OFF]' }
            Write-Host "  [$($i + 1)] " -NoNewline -ForegroundColor Cyan
            Write-Host "$tag " -NoNewline -ForegroundColor $(if ($val) { 'Green' } else { 'Yellow' })
            Write-Host $t.Label -ForegroundColor Gray
        }
        Write-Host ''
        Write-Host '  CFA Protection Mode (Requires Admin):' -ForegroundColor White
        Write-Host '    [E] Enable (Block)    [A] Audit Only    [D] Disable' -ForegroundColor Cyan
        Write-Host ''
        Write-TuiFooter -HintText '[1-8] Toggle Safety Rule  [E/A/D] Set CFA Mode  [Esc] Save & Back'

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

    $menuItems = @(
        @{ Key = '1'; Title = 'Allowed Apps — Bulk Manage & Safety Audit'; Desc = 'Inspect, filter, audit stale/risky entries, and bulk-remove' },
        @{ Key = '2'; Title = 'Folder Scan — Safe Bulk Add';               Desc = 'Scan any folder with LOLBin, PE, Signature & Defender checks' },
        @{ Key = '3'; Title = 'Recent CFA Blocked Events (1123 / 1124)';   Desc = 'Review Defender blocks and safely bulk-allow legitimate apps' },
        @{ Key = '4'; Title = 'Protected Folders Manager';                 Desc = 'View, add, or remove custom CFA protected directories' },
        @{ Key = '5'; Title = 'Backups & Snapshot Restore';                Desc = 'Create JSON backups or roll back whitelist changes' },
        @{ Key = '6'; Title = 'Safety Policy & CFA Protection Mode';       Desc = 'Configure scanner rules and switch Block / Audit / Disabled' }
    )

    $cursor = 0
    while ($true) {
        $envStatus = Get-DefenderEnvironmentStatus
        $state = Get-CfaState

        Write-TuiHeader -ViewTitle 'Dashboard' -EnvStatus $envStatus -CfaState $state

        # Two-pane dashboard: ACTIONS (left) + DETAILS & STATUS (right)
        $dimDash = Get-ConsoleDimensions
        $leftW = [Math]::Max(32, [Math]::Min(56, [Math]::Floor($dimDash.Width * 0.44)))
        $rightW = [Math]::Max(24, $dimDash.Width - $leftW - 1)
        $leftInner = [Math]::Max(1, $leftW - 2)
        $rightInner = [Math]::Max(1, $rightW - 2)
        $leftBorder = [ConsoleColor]::Cyan
        $rightBorder = [ConsoleColor]::Gray
        $highlightBg = [ConsoleColor]::DarkBlue

        $modeColor = switch ($state.ModeCode) {
            1 { 'Green' }
            2 { 'Yellow' }
            0 { 'Red' }
            default { 'Gray' }
        }
        $privValue = if ($envStatus.IsAdministrator) { 'Administrator' } else { 'Standard (read-only)' }
        $privColor = if ($envStatus.IsAdministrator) { 'Green' } else { 'Yellow' }
        $rightLines = @(
            @{ Kind = 'kv'; Label = 'CFA Mode'; Value = [string]$state.ModeLabel; ValueColor = $modeColor },
            @{ Kind = 'kv'; Label = 'Allowed Apps'; Value = [string]$state.AllowedCount; ValueColor = 'White' },
            @{ Kind = 'kv'; Label = 'Protected Folders'; Value = [string]$state.ProtectedCount; ValueColor = 'White' },
            @{ Kind = 'kv'; Label = 'Privilege'; Value = $privValue; ValueColor = $privColor },
            @{ Kind = 'kv'; Label = 'PowerShell'; Value = "PS $($PSVersionTable.PSVersion.Major).$($PSVersionTable.PSVersion.Minor)"; ValueColor = 'White' },
            @{ Kind = 'sep' },
            @{ Kind = 'text'; Text = 'NOTES:'; Fg = 'White' }
        )
        if ($state.Error) {
            $rightLines += @{ Kind = 'text'; Text = "Could not read Defender prefs: $($state.Error)"; Fg = 'Red' }
        } elseif (-not $envStatus.IsAdministrator) {
            $rightLines += @{ Kind = 'text'; Text = 'Running in READ-ONLY mode.'; Fg = 'Yellow' }
            $rightLines += @{ Kind = 'text'; Text = 'Press [E] to relaunch elevated.'; Fg = 'Yellow' }
        } else {
            $rightLines += @{ Kind = 'text'; Text = 'Running as Administrator.'; Fg = 'Green' }
            $rightLines += @{ Kind = 'text'; Text = 'All actions available.'; Fg = 'Gray' }
        }

        $totalLines = [Math]::Max($menuItems.Count + 2, $rightLines.Count + 2)
        $kvLabelW = 17

        for ($i = 0; $i -lt $totalLines; $i++) {
            if ($i -eq 0) {
                Write-Host ($g.TLq + $g.BTop + ' ') -NoNewline -ForegroundColor $leftBorder
                Write-Host 'ACTIONS' -NoNewline -ForegroundColor Cyan
                Write-Host (' ' + ($g.BTop * [Math]::Max(0, $leftW - 12)) + $g.TRq) -NoNewline -ForegroundColor $leftBorder
            } elseif ($i -eq $totalLines - 1) {
                Write-Host ($g.BLq + ($g.BBottom * [Math]::Max(0, $leftW - 2)) + $g.BRq) -NoNewline -ForegroundColor $leftBorder
            } elseif (($i - 1) -lt $menuItems.Count) {
                $m = $menuItems[$i - 1]
                $isCur = (($i - 1) -eq $cursor)
                $ptr = if ($isCur) { $g.Ptr } else { ' ' }
                $keySeg = " $ptr [$($m.Key)] "
                $avail = [Math]::Max(10, $leftInner - $keySeg.Length)
                $titleFit = Format-TruncatedText -Text $m.Title -MaxLength $avail
                $descFit = ''
                $descRoom = $avail - $titleFit.Length - 3
                if ($descRoom -ge 8) {
                    $descFit = Format-TruncatedText -Text " — $($m.Desc)" -MaxLength $descRoom
                }
                $trailLen = [Math]::Max(0, $leftInner - $keySeg.Length - $titleFit.Length - $descFit.Length)
                $trail = ' ' * $trailLen

                Write-Host $g.BLeft -NoNewline -ForegroundColor $leftBorder
                if ($isCur) {
                    Write-Host $keySeg -NoNewline -ForegroundColor White -BackgroundColor $highlightBg
                    Write-Host $titleFit -NoNewline -ForegroundColor White -BackgroundColor $highlightBg
                    Write-Host ($descFit + $trail) -NoNewline -ForegroundColor Gray -BackgroundColor $highlightBg
                } else {
                    Write-Host $keySeg -NoNewline -ForegroundColor DarkCyan
                    Write-Host $titleFit -NoNewline -ForegroundColor White
                    Write-Host ($descFit + $trail) -NoNewline -ForegroundColor DarkGray
                }
                Write-Host $g.BRight -NoNewline -ForegroundColor $leftBorder
            } else {
                Write-Host $g.BLeft -NoNewline -ForegroundColor $leftBorder
                Write-Host (' ' * $leftInner) -NoNewline
                Write-Host $g.BRight -NoNewline -ForegroundColor $leftBorder
            }

            Write-Host ' ' -NoNewline

            if ($i -eq 0) {
                $rTitle = 'DETAILS & STATUS'
                Write-Host ($g.TLq + $g.BTop + ' ') -NoNewline -ForegroundColor $rightBorder
                Write-Host $rTitle -NoNewline -ForegroundColor White
                Write-Host (' ' + ($g.BTop * [Math]::Max(0, $rightW - 5 - $rTitle.Length)) + $g.TRq) -ForegroundColor $rightBorder
            } elseif ($i -eq $totalLines - 1) {
                Write-Host ($g.BLq + ($g.BBottom * [Math]::Max(0, $rightW - 2)) + $g.BRq) -ForegroundColor $rightBorder
            } else {
                $rl = $null
                if (($i - 1) -lt $rightLines.Count) { $rl = $rightLines[$i - 1] }

                Write-Host $g.BLeft -NoNewline -ForegroundColor $rightBorder
                if ($null -eq $rl) {
                    Write-Host (' ' * $rightInner) -NoNewline
                } elseif ($rl.Kind -eq 'sep') {
                    Write-Host (' ' + ($g.BTop * [Math]::Max(0, $rightInner - 2)) + ' ') -NoNewline -ForegroundColor DarkGray
                } elseif ($rl.Kind -eq 'kv') {
                    $valFit = Format-TruncatedText -Text ([string]$rl.Value) -MaxLength ([Math]::Max(0, $rightInner - 2 - $kvLabelW - 3))
                    $labelSeg = ' ' + ([string]$rl.Label).PadRight($kvLabelW) + ' : '
                    Write-Host $labelSeg -NoNewline -ForegroundColor Gray
                    Write-Host $valFit -NoNewline -ForegroundColor $rl.ValueColor
                    $usedLen = $labelSeg.Length + $valFit.Length
                    if ($usedLen -lt $rightInner) { Write-Host (' ' * ($rightInner - $usedLen)) -NoNewline }
                } else {
                    $fit = Format-TruncatedText -Text ([string]$rl.Text) -MaxLength ([Math]::Max(0, $rightInner - 2))
                    $line = ' ' + $fit
                    if ($line.Length -lt $rightInner) { $line = $line + (' ' * ($rightInner - $line.Length)) }
                    Write-Host $line -NoNewline -ForegroundColor $rl.Fg
                }
                Write-Host $g.BRight -ForegroundColor $rightBorder
            }
        }
        $elevHint = if (-not $envStatus.IsAdministrator) { '[E] Elevate Admin  ' } else { '' }
        Write-TuiFooter -HintText "[Up/Dn] Navigate  [Enter / 1-6] Open  $elevHint[R] Refresh  [Q] Quit"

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
    }
}

Export-ModuleMember -Function @('Start-CfaTuiLoop')
