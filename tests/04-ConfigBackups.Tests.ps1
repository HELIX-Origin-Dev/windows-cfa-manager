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

