Set-StrictMode -Version Latest

function Get-TuiGlyphs {
    [CmdletBinding()]
    param()

    $useUnicode = $false
    try {
        if ($env:WT_SESSION -or [Console]::OutputEncoding.CodePage -eq 65001) {
            $useUnicode = $true
        }
    } catch {
        $useUnicode = $false
    }

    if ($useUnicode) {
        return [pscustomobject]@{
            TL = [char]0x250C; TR = [char]0x2510; BL = [char]0x2514; BR = [char]0x2518
            H  = [char]0x2500; V  = [char]0x2502; ML = [char]0x251C; MR = [char]0x2524
            Ptr = [char]0x25B8; Dot = [char]0x2022; Check = 'x'
        }
    }

    return [pscustomobject]@{
        TL = '+'; TR = '+'; BL = '+'; BR = '+'
        H  = '-'; V  = '|'; ML = '+'; MR = '+'
        Ptr = '>'; Dot = '*'; Check = 'x'
    }
}

function Get-ConsoleDimensions {
    [CmdletBinding()]
    param()

    $w = 100
    $h = 30
    try {
        $w = [Math]::Max(76, [Math]::Min(140, [Console]::WindowWidth - 1))
        $h = [Math]::Max(22, [Console]::WindowHeight)
    } catch {
        $w = 100
        $h = 30
    }
    return [pscustomobject]@{ Width = $w; Height = $h }
}

function Format-TruncatedText {
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [string]$Text = '',
        [int]$MaxLength = 40,
        [switch]$FromLeft
    )

    if ($MaxLength -le 0) { return '' }
    if ($Text.Length -le $MaxLength) { return $Text }
    if ($MaxLength -le 3) { return $Text.Substring(0, $MaxLength) }
    if ($FromLeft) {
        return '...' + $Text.Substring($Text.Length - ($MaxLength - 3))
    }
    return $Text.Substring(0, $MaxLength - 3) + '...'
}

function Get-RiskColor {
    [CmdletBinding()]
    param([string]$RiskLevel)

    switch ($RiskLevel) {
        'SAFE'    { return 'Green' }
        'CAUTION' { return 'Yellow' }
        'HIGH'    { return 'Magenta' }
        'BLOCKED' { return 'Red' }
        'MISSING' { return 'Red' }
        default   { return 'Gray' }
    }
}

function Write-TuiHeader {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ViewTitle,
        [Parameter(Mandatory = $true)]
        [psobject]$EnvStatus,
        [Parameter(Mandatory = $true)]
        [psobject]$CfaState
    )

    $g = Get-TuiGlyphs
    $dim = Get-ConsoleDimensions
    $inner = $dim.Width - 2

    Clear-Host

    $topLine = "$($g.TL)$($g.H * $inner)$($g.TR)"
    $midLine = "$($g.ML)$($g.H * $inner)$($g.MR)"
    $botLine = "$($g.BL)$($g.H * $inner)$($g.BR)"

    Write-Host $topLine -ForegroundColor DarkCyan

    # Row 1: Brand + View Title + Elevation Badge
    $brand = " HELIX Origin $($g.Dot) Windows CFA Manager"
    $roleBadge = if ($EnvStatus.IsAdministrator) { '[ADMIN]' } else { '[READ-ONLY]' }
    $psBadge = "[PS $($PSVersionTable.PSVersion.Major).$($PSVersionTable.PSVersion.Minor)]"
    $rightBadges = "$roleBadge $psBadge "
    $titleRoom = [Math]::Max(10, $inner - $brand.Length - $rightBadges.Length - 3)
    $viewStr = " | " + (Format-TruncatedText -Text $ViewTitle -MaxLength $titleRoom)
    $pad1 = [Math]::Max(0, $inner - $brand.Length - $viewStr.Length - $rightBadges.Length)

    Write-Host $g.V -NoNewline -ForegroundColor DarkCyan
    Write-Host $brand -NoNewline -ForegroundColor Cyan
    Write-Host $viewStr -NoNewline -ForegroundColor White
    Write-Host (' ' * $pad1) -NoNewline
    Write-Host "$roleBadge " -NoNewline -ForegroundColor $(if ($EnvStatus.IsAdministrator) { 'Green' } else { 'Yellow' })
    Write-Host "$psBadge " -NoNewline -ForegroundColor DarkGray
    Write-Host $g.V -ForegroundColor DarkCyan

    Write-Host $midLine -ForegroundColor DarkCyan

    # Row 2: Compact live telemetry strip
    $cfaColor = switch ($CfaState.ModeCode) {
        1 { 'Green' }
        2 { 'Yellow' }
        0 { 'Red' }
        default { 'Gray' }
    }
    $s1 = " CFA: $($CfaState.ModeLabel)"
    $s2 = "  $($g.Dot)  Allowed: $($CfaState.AllowedCount)"
    $s3 = "  $($g.Dot)  Protected Folders: $($CfaState.ProtectedCount)"
    $fullStatus = "$s1$s2$s3"
    $pad2 = [Math]::Max(0, $inner - $fullStatus.Length)

    Write-Host $g.V -NoNewline -ForegroundColor DarkCyan
    Write-Host $s1 -NoNewline -ForegroundColor $cfaColor
    Write-Host $s2 -NoNewline -ForegroundColor Gray
    Write-Host ($s3 + (' ' * $pad2)) -NoNewline -ForegroundColor Gray
    Write-Host $g.V -ForegroundColor DarkCyan

    Write-Host $botLine -ForegroundColor DarkCyan
}

function Write-TuiFooter {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$HintText,
        [string]$StatusMessage = '',
        [ConsoleColor]$StatusColor = 'DarkGray'
    )

    $g = Get-TuiGlyphs
    $dim = Get-ConsoleDimensions
    Write-Host ($g.H * $dim.Width) -ForegroundColor DarkGray
    if ($StatusMessage) {
        Write-Host (" " + (Format-TruncatedText -Text $StatusMessage -MaxLength ($dim.Width - 2))) -ForegroundColor $StatusColor
    }
    Write-Host (" " + (Format-TruncatedText -Text $HintText -MaxLength ($dim.Width - 2))) -ForegroundColor DarkCyan
}

Export-ModuleMember -Function @(
    'Get-TuiGlyphs',
    'Get-ConsoleDimensions',
    'Format-TruncatedText',
    'Get-RiskColor',
    'Write-TuiHeader',
    'Write-TuiFooter'
)
