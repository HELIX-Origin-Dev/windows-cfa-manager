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

