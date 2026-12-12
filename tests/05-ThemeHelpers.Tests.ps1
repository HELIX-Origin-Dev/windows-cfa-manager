# ── 5. Theme & Formatting Helpers ───────────────────────────────────────────
Write-Host '[5] Theme & TUI Helpers' -ForegroundColor Yellow
$glyphs = Get-TuiGlyphs
Assert-Test -Name 'Get-TuiGlyphs returns box-drawing set' -Condition (-not [string]::IsNullOrEmpty($glyphs.TL) -and -not [string]::IsNullOrEmpty($glyphs.H))
$versionText = (Get-Content -LiteralPath (Join-Path $repoRoot 'VERSION') -Raw).Trim()
Assert-Test -Name 'VERSION is the single well-formed version source' -Condition ($versionText -match '^\d+\.\d+\.\d+$') -Detail "Got: '$versionText'"

$truncRight = Format-TruncatedText -Text 'ABCDEFGHIJKLMNO' -MaxLength 8
$truncLeft  = Format-TruncatedText -Text 'C:\Very\Long\Path\To\Executable.exe' -MaxLength 16 -FromLeft
Assert-Test -Name 'Format-TruncatedText right truncation respects MaxLength' -Condition ($truncRight.Length -eq 8)
Assert-Test -Name 'Format-TruncatedText left truncation preserves filename tail' -Condition ($truncLeft.Length -eq 16 -and $truncLeft.EndsWith('.exe'))
Assert-Test -Name 'Get-RiskColor maps BLOCKED to Red' -Condition ((Get-RiskColor -RiskLevel 'BLOCKED') -eq [ConsoleColor]::Red)

