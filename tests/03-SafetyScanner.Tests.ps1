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

