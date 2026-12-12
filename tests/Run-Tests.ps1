<#
.SYNOPSIS
    Automated zero-dependency test suite for Windows CFA Manager (PowerShell 5.1 & 7+).
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$passed = 0
$failed = 0

function Assert-Test {
    param(
        [string]$Name,
        [bool]$Condition,
        [string]$Detail = ''
    )
    if ($Condition) {
        $script:passed++
        Write-Host "  [PASS] $Name" -ForegroundColor Green
    } else {
        $script:failed++
        Write-Host "  [FAIL] $Name" -ForegroundColor Red
        if ($Detail) {
            Write-Host "         $Detail" -ForegroundColor DarkRed
        }
    }
}

Write-Host ''
Write-Host "Windows CFA Manager Test Suite — PowerShell $($PSVersionTable.PSVersion) ($($PSVersionTable.PSEdition))" -ForegroundColor Cyan
Write-Host ('-' * 74) -ForegroundColor DarkGray

# ── 1. PowerShell AST Parse & PS 5.1 Syntax Compatibility ───────────────────
Write-Host '[1] AST Parse & PS 5.1 Compatibility' -ForegroundColor Yellow
$psFiles = @(Get-ChildItem -Path $repoRoot -Recurse -Include '*.ps1', '*.psm1' -File)
Assert-Test -Name "Discovered PowerShell source files ($($psFiles.Count) files)" -Condition ($psFiles.Count -ge 8)

foreach ($f in $psFiles) {
    $tokens = $null
    $errors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errors)
    $rel = $f.FullName.Substring($repoRoot.Length).TrimStart('\')
    $errMsg = if ($errors -and $errors.Count -gt 0) { ($errors | ForEach-Object { $_.Message }) -join '; ' } else { '' }
    Assert-Test -Name "AST parse clean: $rel" -Condition ($null -eq $errors -or $errors.Count -eq 0) -Detail $errMsg

    # Verify zero PS7-only pipeline chain or null-coalescing tokens
    $ps7OnlyTokens = @($tokens | Where-Object { $_.Kind -in @('AndAnd', 'OrOr', 'QuestionQuestion', 'QuestionQuestionEquals') })
    Assert-Test -Name "No PS7-only operators: $rel" -Condition ($ps7OnlyTokens.Count -eq 0) -Detail "Found $($ps7OnlyTokens.Count) PS7-only token(s)"
}

# ── 2. Module Import Check ──────────────────────────────────────────────────
Write-Host '[2] Module Imports' -ForegroundColor Yellow
$modules = @(
    'src\Core\Config.psm1',
    'src\Core\Elevation.psm1',
    'src\Security\SafetyScanner.psm1',
    'src\Core\CfaEngine.psm1',
    'src\UI\Theme.psm1',
    'src\UI\Controls.psm1',
    'src\UI\Views.psm1'
)

foreach ($m in $modules) {
    $full = Join-Path $repoRoot $m
    $loaded = $false
    $err = ''
    try {
        Import-Module -Name $full -Force -DisableNameChecking
        $loaded = $true
    } catch {
        $err = $_.Exception.Message
    }
    Assert-Test -Name "Import module: $m" -Condition $loaded -Detail $err
}

# ── 3. Safety Scanner Unit Tests ────────────────────────────────────────────
Write-Host '[3] SafetyScanner Engine' -ForegroundColor Yellow
$policy = Get-DefaultSafetyPolicy

# 3a. LOLBins hard-blocked
$cmdExe = Join-Path $env:SystemRoot 'System32\cmd.exe'
$psExe  = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$cmdVerdict = Test-CfaExecutableSafety -Path $cmdExe -Policy $policy
$psVerdict  = Test-CfaExecutableSafety -Path $psExe -Policy $policy

Assert-Test -Name 'Blocks cmd.exe as LOLBin' -Condition ($cmdVerdict.RiskLevel -eq 'BLOCKED' -and (-not $cmdVerdict.CanAllow)) -Detail "Got: $($cmdVerdict.RiskLevel) ($($cmdVerdict.SummaryReason))"
Assert-Test -Name 'Blocks powershell.exe as LOLBin' -Condition ($psVerdict.RiskLevel -eq 'BLOCKED' -and (-not $psVerdict.CanAllow)) -Detail "Got: $($psVerdict.RiskLevel) ($($psVerdict.SummaryReason))"

# 3b. Missing file blocked
$missingVerdict = Test-CfaExecutableSafety -Path 'C:\NonExistent_CFA_Test_Dir_99999\missing.exe' -Policy $policy
Assert-Test -Name 'Blocks missing executable path' -Condition ($missingVerdict.RiskLevel -eq 'BLOCKED' -and (-not $missingVerdict.Exists)) -Detail "Got: $($missingVerdict.RiskLevel)"

# 3c. UNC network path blocked
$uncVerdict = Test-CfaExecutableSafety -Path '\\fileserver\share\app.exe' -Policy $policy
Assert-Test -Name 'Blocks UNC network path' -Condition ($uncVerdict.RiskLevel -eq 'BLOCKED') -Detail "Got: $($uncVerdict.RiskLevel)"

# 3d. Signed system binary (notepad.exe) is SAFE
$notepad = Join-Path $env:SystemRoot 'notepad.exe'
if (Test-Path -LiteralPath $notepad) {
    $npVerdict = Test-CfaExecutableSafety -Path $notepad -Policy $policy
    Assert-Test -Name 'Classifies signed Windows notepad.exe as SAFE' -Condition ($npVerdict.RiskLevel -eq 'SAFE' -and $npVerdict.CanAllow) -Detail "Got: $($npVerdict.RiskLevel) | Sig=$($npVerdict.Signature) | $($npVerdict.SummaryReason)"
}

# 3e. Temp fixture tests: non-.exe, fake PE header, volatile Temp path
$fixtureDir = Join-Path ([System.IO.Path]::GetTempPath()) ("cfa-mgr-test-" + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $fixtureDir -Force
try {
    $txtFile = Join-Path $fixtureDir 'readme.txt'
    Set-Content -LiteralPath $txtFile -Value 'not an exe' -Encoding ASCII
    $txtVerdict = Test-CfaExecutableSafety -Path $txtFile -Policy $policy
    Assert-Test -Name 'Blocks non-.exe file (.txt)' -Condition ($txtVerdict.RiskLevel -eq 'BLOCKED') -Detail "Got: $($txtVerdict.RiskLevel)"

    $fakeExe = Join-Path $fixtureDir 'fakeapp.exe'
    Set-Content -LiteralPath $fakeExe -Value 'NOT_A_PE_BINARY' -Encoding ASCII
    $fakeVerdict = Test-CfaExecutableSafety -Path $fakeExe -Policy $policy
    Assert-Test -Name 'Blocks invalid PE header (.exe without MZ)' -Condition ($fakeVerdict.RiskLevel -eq 'BLOCKED' -and (-not $fakeVerdict.IsValidPe)) -Detail "Got: $($fakeVerdict.RiskLevel) | IsValidPe=$($fakeVerdict.IsValidPe)"

    # Valid MZ header (>=64 bytes) inside Temp should still be blocked due to volatile Temp location
    $tempMzExe = Join-Path $fixtureDir 'tempapp.exe'
    $mzBytes = New-Object byte[] 64
    $mzBytes[0] = 0x4D
    $mzBytes[1] = 0x5A
    [System.IO.File]::WriteAllBytes($tempMzExe, $mzBytes)
    $tempMzVerdict = Test-CfaExecutableSafety -Path $tempMzExe -Policy $policy
    Assert-Test -Name 'Blocks executable inside volatile Temp directory' -Condition ($tempMzVerdict.RiskLevel -eq 'BLOCKED' -and $tempMzVerdict.IsValidPe) -Detail "Got: $($tempMzVerdict.RiskLevel) | $($tempMzVerdict.SummaryReason)"

    # Recursive folder scan should discover both .exe files and ignore .txt
    $scanItems = @(Invoke-FolderExecutableScan -DirectoryPath $fixtureDir -Policy $policy)
    Assert-Test -Name 'Invoke-FolderExecutableScan finds only .exe files (2 of 3)' -Condition ($scanItems.Count -eq 2) -Detail "Found: $($scanItems.Count)"
} finally {
    if (Test-Path -LiteralPath $fixtureDir) {
        Remove-Item -LiteralPath $fixtureDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# ── 4. Config & Backup Roundtrip (Isolated Env) ─────────────────────────────
Write-Host '[4] Config Policy & Backup Listing (Isolated Sandbox)' -ForegroundColor Yellow
$sandboxRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("cfa-mgr-env-" + [guid]::NewGuid().ToString('N'))
$origAppData = $env:APPDATA
$origLocalAppData = $env:LOCALAPPDATA
try {
    $env:APPDATA = Join-Path $sandboxRoot 'Roaming'
    $env:LOCALAPPDATA = Join-Path $sandboxRoot 'Local'

    $dirs = Get-CfaAppDirs
    Assert-Test -Name 'Creates AppData/LocalAppData directory structure' -Condition ((Test-Path $dirs.ConfigDir) -and (Test-Path $dirs.BackupDir) -and (Test-Path $dirs.LogDir))

    $cfgRoot = Join-Path $sandboxRoot 'config'
    $customPolicy = Get-DefaultSafetyPolicy
    $customPolicy.FlagUnsignedAsHighRisk = $true
    $customPolicy.ScanRecursiveMaxDepth = 6
    Save-SafetyPolicy -Policy $customPolicy -ConfigRoot $cfgRoot

    Assert-Test -Name 'Save writes modular config/policy.ini' -Condition (Test-Path -LiteralPath (Join-Path $cfgRoot 'policy.ini'))

    $reloaded = Get-SafetyPolicy -ConfigRoot $cfgRoot
    Assert-Test -Name 'Persists and reloads Safety Policy INI cleanly' -Condition ($reloaded.FlagUnsignedAsHighRisk -eq $true -and $reloaded.ScanRecursiveMaxDepth -eq 6)

    $legacyPolicy = Get-DefaultSafetyPolicy
    $legacyPolicy.ScanRecursiveMaxDepth = 9
    $legacyPolicy | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $dirs.PolicyFile -Encoding UTF8
    $legacyReloaded = Get-SafetyPolicy -ConfigRoot (Join-Path $sandboxRoot 'empty-config')
    Assert-Test -Name 'Legacy AppData policy.json loads as fallback when INI absent' -Condition ($legacyReloaded.ScanRecursiveMaxDepth -eq 9)

    # Write a synthetic backup JSON matching CfaEngine schema and verify Get-CfaBackups parses it cleanly
    $sampleBackup = Join-Path $dirs.BackupDir 'cfa-backup-20261209-120000-test.json'
    [pscustomobject]@{
        schemaVersion    = 1
        createdAt        = '2026-12-09T12:00:00Z'
        label            = 'test'
        modeCode         = 1
        modeLabel        = 'Enabled (Block)'
        allowedApps      = @('C:\Windows\notepad.exe')
        protectedFolders = @('C:\ProtectedTest')
    } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $sampleBackup -Encoding UTF8

    $backups = @(Get-CfaBackups -BackupDir $dirs.BackupDir)
    Assert-Test -Name 'Parses CFA JSON backup snapshots cleanly' -Condition ($backups.Count -eq 1 -and $backups[0].AllowedCount -eq 1 -and $backups[0].ModeLabel -eq 'Enabled (Block)')
} finally {
    $env:APPDATA = $origAppData
    $env:LOCALAPPDATA = $origLocalAppData
    if (Test-Path -LiteralPath $sandboxRoot) {
        Remove-Item -LiteralPath $sandboxRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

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

# ── Summary ─────────────────────────────────────────────────────────────────
Write-Host ('-' * 74) -ForegroundColor DarkGray
Write-Host "Passed: $passed | Failed: $failed" -ForegroundColor $(if ($failed -eq 0) { 'Green' } else { 'Red' })
if ($failed -gt 0) {
    exit 1
}
exit 0
