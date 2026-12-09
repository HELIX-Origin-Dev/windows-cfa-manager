# Contributing to Windows CFA Manager

Thank you for contributing to **Windows CFA Manager** by **HELIX Origin**.

## Compatibility Requirements

Every PowerShell file (`.ps1` and `.psm1`) **must** run cleanly on both:

- **Windows PowerShell 5.1** (`Desktop` edition)
- **PowerShell 7+** (`Core` edition)

Specifically:

- Do **not** use PowerShell 7-only syntax (`??`, `??=`, `?:`, `&&`, `||`, `ForEach-Object -Parallel`).
- Keep `Set-StrictMode -Version Latest` enabled in all modules and entrypoints.
- Guard console rendering with `[Console]::WindowWidth` / `Get-ConsoleDimensions` and ASCII fallbacks for legacy `conhost.exe`.
- Never relax hard-blocked LOLBin or volatile-path defaults in `src/Security/SafetyScanner.psm1` without clear security justification and matching tests.

## Local Verification

Run the automated test suite in both shells before opening a pull request:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
```

## Pull Request Checklist

1. Keep changes modular inside the appropriate `src/Core`, `src/Security`, or `src/UI` module.
2. Add or update unit tests in `tests/Run-Tests.ps1`.
3. Update `docs/` and `CHANGELOG.md` (under `[Unreleased]`) when user-facing behavior changes.
4. Confirm CI passes on both Windows PowerShell 5.1 and PowerShell 7.
