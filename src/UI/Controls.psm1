Set-StrictMode -Version Latest

function Read-TuiKey {
    [CmdletBinding()]
    param()
    return [Console]::ReadKey($true)
}

function Read-TuiConfirmation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Prompt,
        [string]$Detail = ''
    )

    Write-Host ''
    if ($Detail) {
        Write-Host "  $Detail" -ForegroundColor Gray
    }
    Write-Host "  $Prompt [Y/N]: " -NoNewline -ForegroundColor Yellow
    while ($true) {
        $k = Read-TuiKey
        if ($k.Key -eq [ConsoleKey]::Y) {
            Write-Host 'Y' -ForegroundColor Green
            return $true
        }
        if ($k.Key -eq [ConsoleKey]::N -or $k.Key -eq [ConsoleKey]::Escape) {
            Write-Host 'N' -ForegroundColor Red
            return $false
        }
    }
}

function Read-TuiTextInput {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Label,
        [string]$DefaultValue = ''
    )

    Write-Host ''
    if ($DefaultValue) {
        Write-Host "  $Label [$DefaultValue]: " -NoNewline -ForegroundColor Cyan
    } else {
        Write-Host "  $Label`: " -NoNewline -ForegroundColor Cyan
    }
    $raw = Read-Host
    if ([string]::IsNullOrWhiteSpace($raw)) { return $DefaultValue }
    return $raw.Trim().Trim('"')
}

function Show-FolderPickerDialog {
    <#
    .SYNOPSIS
      Opens the native Windows FolderBrowserDialog when available (falls back cleanly to text input).
    #>
    [CmdletBinding()]
    param(
        [string]$Description = 'Select a folder to scan for executables'
    )

    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = $Description
        $dlg.ShowNewFolderButton = $false
        $res = $dlg.ShowDialog()
        $selected = if ($res -eq [System.Windows.Forms.DialogResult]::OK) { $dlg.SelectedPath } else { '' }
        $dlg.Dispose()
        return $selected
    } catch {
        return ''
    }
}

function Invoke-TuiMultiSelectList {
    <#
    .SYNOPSIS
      Compact, flicker-free keyboard multi-select scrollable table for PowerShell 5.1 & 7+.
      Returns [pscustomobject]@{ Action = 'Confirm'|'Back'|'CustomKey'; Key = ...; Selected = @(...); Current = ... }.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ViewTitle,
        [Parameter(Mandatory = $true)]
        [psobject]$EnvStatus,
        [Parameter(Mandatory = $true)]
        [psobject]$CfaState,
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [psobject[]]$Items,
        [Parameter(Mandatory = $true)]
        [scriptblock]$FormatRow,
        [scriptblock]$FormatDetail,
        [string]$PrimaryActionLabel = 'Apply Selected',
        [string]$ExtraHints = '',
        [char[]]$CustomKeys = @(),
        [switch]$AllowBlockedSelect
    )

    $g = Get-TuiGlyphs
    $selectedMap = @{}
    for ($i = 0; $i -lt $Items.Count; $i++) {
        $item = $Items[$i]
        $defSel = $false
        if ($null -ne $item.PSObject.Properties['DefaultSelect'] -and $item.DefaultSelect) {
            $defSel = $true
        }
        $selectedMap[$i] = $defSel
    }

    $filter = ''
    $cursor = 0
    $scroll = 0
    $statusMsg = ''
    $statusCol = [ConsoleColor]::DarkGray

    while ($true) {
        $dim = Get-ConsoleDimensions
        # Filter indices
        $visibleIndices = New-Object System.Collections.Generic.List[int]
        for ($i = 0; $i -lt $Items.Count; $i++) {
            if (-not $filter) {
                $visibleIndices.Add($i)
            } else {
                $rowObj = & $FormatRow $Items[$i]
                $hay = ($rowObj.SearchText)
                if ($hay -and $hay.IndexOf($filter, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
                    $visibleIndices.Add($i)
                }
            }
        }

        if ($visibleIndices.Count -eq 0) {
            $cursor = 0
            $scroll = 0
        } else {
            if ($cursor -ge $visibleIndices.Count) { $cursor = $visibleIndices.Count - 1 }
            if ($cursor -lt 0) { $cursor = 0 }
        }

        $pageSize = [Math]::Max(6, $dim.Height - 13)
        if ($cursor -lt $scroll) { $scroll = $cursor }
        if ($cursor -ge ($scroll + $pageSize)) { $scroll = $cursor - $pageSize + 1 }

        $selectedCount = (@($selectedMap.Keys | Where-Object { $selectedMap[$_] })).Count

        Write-TuiHeader -ViewTitle $ViewTitle -EnvStatus $EnvStatus -CfaState $CfaState

        # Two-pane layout: list panel (left, sky border) + details/status
        # panel (right, gray border) with compact selection progress.
        $leftW = [Math]::Max(32, [Math]::Min(56, [Math]::Floor($dim.Width * 0.44)))
        $rightW = [Math]::Max(24, $dim.Width - $leftW - 1)
        $leftInner = [Math]::Max(1, $leftW - 2)
        $rightInner = [Math]::Max(1, $rightW - 2)
        $leftBorder = [ConsoleColor]::Cyan
        $rightBorder = [ConsoleColor]::Gray
        $highlightBg = [ConsoleColor]::DarkBlue
        $end = -1
        if ($visibleIndices.Count -gt 0) { $end = [Math]::Min($visibleIndices.Count - 1, $scroll + $pageSize - 1) }

        $detailLines = @()
        if ($visibleIndices.Count -gt 0 -and $FormatDetail) {
            $detailText = & $FormatDetail $Items[$visibleIndices[$cursor]]
            $detailLines = @($detailText -split '\|' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        }
        if ($detailLines.Count -eq 0) { $detailLines = @('No item highlighted.') }
        $percent = 0
        if ($visibleIndices.Count -gt 0) { $percent = [int][Math]::Round(100 * $selectedCount / $visibleIndices.Count) }
        $filterVal = if ($filter) { $filter } else { '(none)' }

        $rightLines = @()
        foreach ($seg in $detailLines) { $rightLines += @{ Kind = 'text'; Text = $seg; Fg = 'Cyan' } }
        $rightLines += @{ Kind = 'sep' }
        $rightLines += @{ Kind = 'kv'; Label = 'Selected'; Value = [string]$selectedCount }
        $rightLines += @{ Kind = 'kv'; Label = 'Visible'; Value = "$($visibleIndices.Count)/$($Items.Count)" }
        $rightLines += @{ Kind = 'kv'; Label = 'Filter'; Value = $filterVal }
        $rightLines += @{ Kind = 'sep' }
        $rightLines += @{ Kind = 'text'; Text = 'COMPACT PROGRESS:'; Fg = 'White' }
        $rightLines += @{ Kind = 'text'; Text = 'Selected items'; Fg = 'Gray' }
        $rightLines += @{ Kind = 'progress'; Percent = $percent }

        $totalLines = [Math]::Max($pageSize + 2, $rightLines.Count + 2)
        $leftTitle = Format-TruncatedText -Text $ViewTitle -MaxLength ([Math]::Max(0, $leftW - 6))
        $kvLabelW = 10

        for ($i = 0; $i -lt $totalLines; $i++) {
            # Left pane segment
            if ($i -eq 0) {
                Write-Host ($g.TLq + $g.BTop + ' ') -NoNewline -ForegroundColor $leftBorder
                Write-Host $leftTitle -NoNewline -ForegroundColor Cyan
                Write-Host (' ' + ($g.BTop * [Math]::Max(0, $leftW - 5 - $leftTitle.Length)) + $g.TRq) -NoNewline -ForegroundColor $leftBorder
            } elseif ($i -eq $totalLines - 1) {
                Write-Host ($g.BLq + ($g.BBottom * [Math]::Max(0, $leftW - 2)) + $g.BRq) -NoNewline -ForegroundColor $leftBorder
            } elseif ($i -le $pageSize -and ($scroll + $i - 1) -le $end) {
                $v = $scroll + $i - 1
                $idx = $visibleIndices[$v]
                $item = $Items[$idx]
                $isCur = ($v -eq $cursor)
                $isSel = [bool]$selectedMap[$idx]
                $canSel = $true
                if (-not $AllowBlockedSelect -and $null -ne $item.PSObject.Properties['CanAllow'] -and (-not $item.CanAllow)) {
                    $canSel = $false
                }
                $row = & $FormatRow $item
                $ptr = if ($isCur) { $g.Ptr } else { ' ' }
                $box = if (-not $canSel) { '[!]' } elseif ($isSel) { "[$($g.Check)]" } else { '[ ]' }
                $badge = $row.Badge.PadRight(9)
                $boxColor = if (-not $canSel) { 'Red' } elseif ($isSel) { 'Green' } else { 'DarkGray' }
                $prefixLen = 8 + $badge.Length
                $labelWidth = [Math]::Max(8, $leftInner - $prefixLen)
                $text = Format-TruncatedText -Text $row.Label -MaxLength $labelWidth -FromLeft:$row.TruncateLeft
                $trailLen = [Math]::Max(0, $leftInner - $prefixLen - $text.Length)
                $trail = ' ' * $trailLen

                Write-Host $g.BLeft -NoNewline -ForegroundColor $leftBorder
                if ($isCur) {
                    Write-Host " $ptr " -NoNewline -ForegroundColor White -BackgroundColor $highlightBg
                    Write-Host "$box " -NoNewline -ForegroundColor $boxColor -BackgroundColor $highlightBg
                    Write-Host "$badge " -NoNewline -ForegroundColor $row.BadgeColor -BackgroundColor $highlightBg
                    Write-Host ($text + $trail) -NoNewline -ForegroundColor White -BackgroundColor $highlightBg
                } else {
                    Write-Host " $ptr " -NoNewline -ForegroundColor DarkGray
                    Write-Host "$box " -NoNewline -ForegroundColor $boxColor
                    Write-Host "$badge " -NoNewline -ForegroundColor $row.BadgeColor
                    Write-Host ($text + $trail) -NoNewline -ForegroundColor Gray
                }
                Write-Host $g.BRight -NoNewline -ForegroundColor $leftBorder
            } else {
                Write-Host $g.BLeft -NoNewline -ForegroundColor $leftBorder
                Write-Host (' ' * $leftInner) -NoNewline
                Write-Host $g.BRight -NoNewline -ForegroundColor $leftBorder
            }

            Write-Host ' ' -NoNewline

            # Right pane segment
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
                    Write-Host $valFit -NoNewline -ForegroundColor White
                    $usedLen = $labelSeg.Length + $valFit.Length
                    if ($usedLen -lt $rightInner) { Write-Host (' ' * ($rightInner - $usedLen)) -NoNewline }
                } elseif ($rl.Kind -eq 'progress') {
                    $pct = [int]$rl.Percent
                    $pctText = ("$pct%").PadLeft(4)
                    $barW = [Math]::Max(4, $rightInner - 9)
                    $filled = [int][Math]::Round($barW * $pct / 100)
                    Write-Host ' [' -NoNewline -ForegroundColor Gray
                    if ($filled -gt 0) { Write-Host ($g.BarFull * $filled) -NoNewline -ForegroundColor White }
                    if ($filled -lt $barW) { Write-Host ($g.BarEmpty * ($barW - $filled)) -NoNewline -ForegroundColor DarkGray }
                    Write-Host ('] ' + $pctText) -NoNewline -ForegroundColor Green
                    $usedLen = 2 + $barW + 2 + $pctText.Length
                    $padLen = [Math]::Max(1, $rightInner - $usedLen)
                    Write-Host (' ' * $padLen) -NoNewline
                } else {
                    $fit = Format-TruncatedText -Text ([string]$rl.Text) -MaxLength ([Math]::Max(0, $rightInner - 2))
                    $line = ' ' + $fit
                    if ($line.Length -lt $rightInner) { $line = $line + (' ' * ($rightInner - $line.Length)) }
                    Write-Host $line -NoNewline -ForegroundColor $rl.Fg
                }
                Write-Host $g.BRight -ForegroundColor $rightBorder
            }
        }

        $hint = "[Up/Dn] Move  [Left/Right] Page  [Space] Toggle  [A] All Safe  [N] None  [/] Filter  [Enter] $PrimaryActionLabel  [Esc] Back"
        if ($ExtraHints) { $hint = "$hint  $ExtraHints" }
        Write-TuiFooter -HintText $hint -StatusMessage $statusMsg -StatusColor $statusCol

        $k = Read-TuiKey
        $statusMsg = ''

        switch ($k.Key) {
            ([ConsoleKey]::UpArrow)   { if ($cursor -gt 0) { $cursor-- } }
            ([ConsoleKey]::DownArrow) { if ($cursor -lt ($visibleIndices.Count - 1)) { $cursor++ } }
            ([ConsoleKey]::PageUp)     { $cursor = [Math]::Max(0, $cursor - $pageSize) }
            ([ConsoleKey]::PageDown)   { $cursor = [Math]::Min([Math]::Max(0, $visibleIndices.Count - 1), $cursor + $pageSize) }
            ([ConsoleKey]::LeftArrow)  { $cursor = [Math]::Max(0, $cursor - $pageSize) }
            ([ConsoleKey]::RightArrow) { $cursor = [Math]::Min([Math]::Max(0, $visibleIndices.Count - 1), $cursor + $pageSize) }
            ([ConsoleKey]::Home)      { $cursor = 0 }
            ([ConsoleKey]::End)       { $cursor = [Math]::Max(0, $visibleIndices.Count - 1) }
            ([ConsoleKey]::Spacebar)  {
                if ($visibleIndices.Count -gt 0) {
                    $idx = $visibleIndices[$cursor]
                    $item = $Items[$idx]
                    $canSel = $true
                    if (-not $AllowBlockedSelect -and $null -ne $item.PSObject.Properties['CanAllow'] -and (-not $item.CanAllow)) {
                        $canSel = $false
                    }
                    if ($canSel) {
                        $selectedMap[$idx] = -not [bool]$selectedMap[$idx]
                    } else {
                        $statusMsg = "BLOCKED by Safety Policy: $($item.SummaryReason)"
                        $statusCol = [ConsoleColor]::Red
                    }
                }
            }
            ([ConsoleKey]::A) {
                foreach ($idx in $visibleIndices) {
                    $item = $Items[$idx]
                    $canSel = $true
                    if (-not $AllowBlockedSelect -and $null -ne $item.PSObject.Properties['CanAllow'] -and (-not $item.CanAllow)) {
                        $canSel = $false
                    }
                    if ($canSel) { $selectedMap[$idx] = $true }
                }
                $statusMsg = 'Selected all eligible items in current view.'
                $statusCol = [ConsoleColor]::Green
            }
            ([ConsoleKey]::N) {
                foreach ($idx in $visibleIndices) { $selectedMap[$idx] = $false }
                $statusMsg = 'Cleared selection.'
                $statusCol = [ConsoleColor]::DarkGray
            }
            ([ConsoleKey]::Enter) {
                $picked = @()
                for ($i = 0; $i -lt $Items.Count; $i++) {
                    if ($selectedMap[$i]) { $picked += $Items[$i] }
                }
                $curObj = if ($visibleIndices.Count -gt 0) { $Items[$visibleIndices[$cursor]] } else { $null }
                return [pscustomobject]@{
                    Action   = 'Confirm'
                    Key      = 'Enter'
                    Selected = $picked
                    Current  = $curObj
                }
            }
            ([ConsoleKey]::Escape) {
                if ($filter) {
                    $filter = ''
                    $cursor = 0
                    $scroll = 0
                } else {
                    return [pscustomobject]@{ Action = 'Back'; Key = 'Escape'; Selected = @(); Current = $null }
                }
            }
            default {
                if ($k.KeyChar -eq '/') {
                    $filter = Read-TuiTextInput -Label 'Filter text (blank to clear)' -DefaultValue ''
                    $cursor = 0
                    $scroll = 0
                } elseif ($CustomKeys.Count -gt 0) {
                    $chUpper = [char]::ToUpperInvariant($k.KeyChar)
                    if ($CustomKeys -contains $chUpper) {
                        $picked = @()
                        for ($i = 0; $i -lt $Items.Count; $i++) {
                            if ($selectedMap[$i]) { $picked += $Items[$i] }
                        }
                        $curObj = if ($visibleIndices.Count -gt 0) { $Items[$visibleIndices[$cursor]] } else { $null }
                        return [pscustomobject]@{
                            Action   = 'CustomKey'
                            Key      = [string]$chUpper
                            Selected = $picked
                            Current  = $curObj
                        }
                    }
                }
            }
        }
    }
}

Export-ModuleMember -Function @(
    'Read-TuiKey',
    'Read-TuiConfirmation',
    'Read-TuiTextInput',
    'Show-FolderPickerDialog',
    'Invoke-TuiMultiSelectList'
)
