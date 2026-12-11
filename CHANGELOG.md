# Changelog

All notable changes to **Windows CFA Manager** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.1] - 2026-12-11

### Changed
- Standardized the master logo border to the org-wide frame (rounded rect inset 40, radius 220, 28px gradient stroke @1024) via the new `scripts/assets/standardize-master-border.mjs`, and regenerated all branding icons (PNG size set and ICOs) via the new `scripts/assets/generate-icons.mjs`.
- Regenerated all social cards (GitHub, OpenGraph, X/Twitter) and platform banners as **brand-only assets** with no UI screenshots or version numbers, via per-repo `generate-social-preview.mjs`/`generate-banners.mjs` generators.

## [0.1.0] - 2026-12-09

### Added

- Modular PowerShell 5.1 & 7+ architecture (`src/Core`, `src/Security`, `src/UI`).
- Compact flicker-free TUI with adaptive Unicode/ASCII box drawing, live search filtering, and keyboard-driven multi-select tables.
- Multi-layer `SafetyScanner` engine blocking 40+ LOLBins/script interpreters, non-`.exe` files, missing/invalid PE (`MZ`) headers, volatile Temp/Downloads/Recycle Bin paths, UNC/removable drives, tampered/untrusted Authenticode signatures, and flagging world-writable parent folders (atomic write ACL mask) and updater helpers.
- Optional Windows Defender `MpCmdRun.exe` custom threat scanning on candidate executables before whitelisting.
- Bulk Allowed Apps management & safety audit with one-key `[X]` cleanup of stale/missing or blocked entries.
- Recursive Folder Scan & Safe Bulk Add with preselection of `SAFE` binaries only.
- Windows Event Log reader for Defender CFA block events (Event IDs `1123` and `1124`) with safe bulk-allow workflow.
- Protected Folders manager and CFA Protection Mode switcher (`Block`, `Audit Only`, `Disabled`).
- Automatic JSON snapshot backups in `%LOCALAPPDATA%\HELIX Origin\Windows CFA Manager\Backups` and full snapshot restore.
- Headless CLI automation modes (`-Audit`, `-ScanFolder`, `-AutoAllow`, `-RunDefenderScan`, `-Backup`, `-WhatIf`, `-Json`) and `Start-CfaManager.cmd` double-click launcher.
- Zero-dependency automated test suite (`tests/Run-Tests.ps1`) verified under Windows PowerShell 5.1 and PowerShell 7+ CI workflows.
- Modular mdBook documentation site (`docs/user/*` and `docs/developer/*`) published via GitHub Actions to `windows-cfa-manager.helix-origin.club`.
- Plain-text packaged release documentation (`README.txt`), complete `.github/branding/` brand kit (26 assets), and `.github/workflows/release.yml` packaging strictly runtime scripts, `README.txt`, and `LICENSE` (excluding all `.md` and non-script files).
