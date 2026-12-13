---
title: "Testing & CI"
description: "Windows CFA Manager ships with a zero-dependency modular test suite: tests/Run-Tests.ps1 is a thin runner over per-area suites ( 01-AstCompatibility, 02-ModuleImports,"
slug: "developer/testing-and-ci"
category: "Developer"
weight: 8
---

## Running the Test Suite Locally

Windows CFA Manager ships with a zero-dependency **modular** test suite: `tests/Run-Tests.ps1` is a thin runner over per-area suites (`01-AstCompatibility`, `02-ModuleImports`, `03-SafetyScanner`, `04-ConfigBackups`, `05-ThemeHelpers`) sharing `_harness.ps1`:

```powershell
# Windows PowerShell 5.1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1

# PowerShell 7+
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1

# Targeted suites only (-Filter matches suite file names; -ListSuites lists them)
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1 -Filter ConfigBackups
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1 -Filter SafetyScanner
```

## What the Suite Verifies

1. **AST Parse & PS 5.1 Compatibility:** Parses every `.ps1` and `.psm1` file with PowerShell's AST parser and asserts zero syntax errors and zero PowerShell 7-only operator tokens.
2. **Module Loading:** Imports all 7 modules in dependency order under `Set-StrictMode -Version Latest`.
3. **SafetyScanner Rules:** Verifies LOLBin hard-blocking (`cmd.exe`, `powershell.exe`), missing paths, UNC paths, signed Windows executables (`notepad.exe` -> `SAFE`), non-`.exe` rejection, invalid PE header rejection, volatile `%TEMP%` blocking, and recursive folder scanning.
4. **Config & Backups (Sandboxed):** Redirects `APPDATA` and `LOCALAPPDATA` to an isolated temporary directory and passes a sandboxed modular INI config root to verify `config/policy.ini` persistence, legacy `policy.json` fallback, and JSON backup parsing without touching the user's real profile.
5. **TUI Theme Helpers:** Verifies adaptive glyphs, left/right truncation, and risk color mappings.

## GitHub Actions Workflows

- **`.github/workflows/ci.yml`:** Runs `tests/Run-Tests.ps1` and a headless `-ScanFolder -WhatIf` smoke test on `windows-latest` across a matrix of both `powershell` (5.1) and `pwsh` (7+).
- **`.github/workflows/pages.yml`:** Builds the mdBook site with `mdbook-mermaid`, copies `docs/CNAME` and `docs/health`, and deploys to GitHub Pages (`windows-cfa-manager.helix-origin.club`).
