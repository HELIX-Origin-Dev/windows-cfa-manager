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

        # Compact filter & selection bar
        $filterLabel = if ($filter) { "Filter: '$filter'" } else { "Filter: (none — press '/' to search)" }
        Write-Host ("  Items: $($visibleIndices.Count)/$($Items.Count)  $($g.Dot)  Selected: $selectedCount  $($g.Dot)  $filterLabel") -ForegroundColor DarkGray
        Write-Host ($g.H * $dim.Width) -ForegroundColor DarkGray

        if ($visibleIndices.Count -eq 0) {
            Write-Host ''
            Write-Host '  No items to display.' -ForegroundColor DarkGray
            for ($pad = 0; $pad -lt ($pageSize - 2); $pad++) { Write-Host '' }
        } else {
            $end = [Math]::Min($visibleIndices.Count - 1, $scroll + $pageSize - 1)
            for ($v = $scroll; $v -le $end; $v++) {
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
                $labelWidth = [Math]::Max(20, $dim.Width - 20)
                $text = Format-TruncatedText -Text $row.Label -MaxLength $labelWidth -FromLeft:$row.TruncateLeft

                Write-Host " $ptr " -NoNewline -ForegroundColor $(if ($isCur) { 'Cyan' } else { 'DarkGray' })
                Write-Host "$box " -NoNewline -ForegroundColor $(if (-not $canSel) { 'Red' } elseif ($isSel) { 'Green' } else { 'DarkGray' })
                Write-Host "$badge " -NoNewline -ForegroundColor $row.BadgeColor
                if ($isCur) {
                    Write-Host $text -ForegroundColor White -BackgroundColor DarkBlue
                } else {
                    Write-Host $text -ForegroundColor Gray
                }
            }
            for ($pad = ($end - $scroll + 1); $pad -lt $pageSize; $pad++) { Write-Host '' }
        }

        # Compact single-line detail inspector for highlighted item
        Write-Host ($g.H * $dim.Width) -ForegroundColor DarkGray
        if ($visibleIndices.Count -gt 0 -and $FormatDetail) {
            $curItem = $Items[$visibleIndices[$cursor]]
            $detail = & $FormatDetail $curItem
            Write-Host ("  " + (Format-TruncatedText -Text $detail -MaxLength ($dim.Width - 3))) -ForegroundColor Cyan
        } else {
            Write-Host '  Use Up/Down to navigate, Space to toggle.' -ForegroundColor DarkGray
        }

        $hint = "[Up/Dn] Move  [Space] Toggle  [A] All Safe  [N] None  [/] Filter  [Enter] $PrimaryActionLabel  [Esc] Back"
        if ($ExtraHints) { $hint = "$hint  $ExtraHints" }
        Write-TuiFooter -HintText $hint -StatusMessage $statusMsg -StatusColor $statusCol

        $k = Read-TuiKey
        $statusMsg = ''

        switch ($k.Key) {
            ([ConsoleKey]::UpArrow)   { if ($cursor -gt 0) { $cursor-- } }
            ([ConsoleKey]::DownArrow) { if ($cursor -lt ($visibleIndices.Count - 1)) { $cursor++ } }
            ([ConsoleKey]::PageUp)    { $cursor = [Math]::Max(0, $cursor - $pageSize) }
            ([ConsoleKey]::PageDown)  { $cursor = [Math]::Min([Math]::Max(0, $visibleIndices.Count - 1), $cursor + $pageSize) }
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
