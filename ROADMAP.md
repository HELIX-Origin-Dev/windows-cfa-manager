# Roadmap

This roadmap tracks feature milestones for **Windows CFA Manager** by **HELIX Origin**. Version numbers are assigned only at release time.

## Milestone 1 — Core Engine & Multi-Layer Safety Scanner (Complete)

- [x] PowerShell 5.1 & 7+ dual-compatible modular codebase (`Set-StrictMode -Version Latest`).
- [x] `SafetyScanner` risk classification (`SAFE`, `CAUTION`, `HIGH`, `BLOCKED`) covering LOLBins, PE `MZ` validation, Authenticode verification, volatile/network/removable paths, updater patterns, and atomic write ACL checks.
- [x] Optional Windows Defender `MpCmdRun.exe` custom file scan integration.
- [x] `CfaEngine` bulk add/remove with batch execution and per-item fallback, protected folders management, and CFA mode control.
- [x] Automatic JSON configuration snapshots and point-in-time restore in `%LOCALAPPDATA%`.

## Milestone 2 — Compact Interactive TUI & Headless CLI (Complete)

- [x] Compact, flicker-free keyboard TUI with adaptive Unicode/ASCII glyphs for Windows Terminal and legacy `conhost.exe`.
- [x] Multi-select list control with live `/` search filter, `Space`/`A`/`N` selection, and `BLOCKED` safety guards.
- [x] Six interactive views: Allowed Apps Audit, Folder Scan Bulk Add, Recent Blocked Events (`1123`/`1124`), Protected Folders, Backups & Restore, and Safety Policy / CFA Mode.
- [x] Headless CLI flags (`-Audit`, `-ScanFolder`, `-AutoAllow`, `-Backup`, `-WhatIf`, `-Json`) and `app.cmd` launcher.

## Milestone 3 — Verification, CI & Documentation (Complete)

- [x] Automated test suite (`tests/Run-Tests.ps1`) covering AST parsing, PS 5.1 operator checks, Safety Scanner rules, policy persistence, and backup parsing.
- [x] GitHub Actions CI running tests on both Windows PowerShell 5.1 and PowerShell 7+.
- [x] Modular mdBook documentation (`docs/user/*` and `docs/developer/*`) published to `https://windows-cfa-manager.helix-origin.club/`.

## Milestone 4 — Advanced Enterprise & Power-User Enhancements (Planned)

- [ ] Custom user allow/deny regex rules and trusted publisher pinning in `policy.json`.
- [ ] Diff preview comparing two saved JSON backups or comparing current CFA state against a baseline profile.
- [ ] Exportable CSV/Markdown audit compliance reports for fleet reviews.
- [ ] Signed PowerShell module packaging (`WindowsCfaManager.psd1`) for PowerShell Gallery / Scoop / WinGet distribution.
