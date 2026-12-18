# Changelog

All notable changes to **Windows CFA Manager** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.4.0] - 2026-12-18

### Added

- **Hidden elevated worker for CFA mutations:** the five engine-level mutations (Allowed Apps add/remove, protected-folder add/remove, policy apply) delegate to a separate minimized elevated process when privilege is needed, with progress piped back into the parent TUI and results merged into the live session. A resident broker started once from `[E]` (one UAC consent) serves later operations silently — no visible worker window.
- **WCFAM shorthand** in title bars and identifier contexts (test banners, window title) per the org naming scheme, carried into portal catalog cards.

### Changed

- **Config layout standardized:** main ini stays the generic `config/policy.ini` (org config-layout standard: purpose-named ini files inside `config\`).
- **Uniform TUI padding:** title bar, bottom bar, and the left actions/list pane now inset text 1 inside their borders, matching the DETAILS/CONSOLE panes (org TUI padding standard).
- **Entry/launcher renamed to the generic scheme:** `Start-CfaManager.ps1`/`Start-CfaManager.cmd` are now `app.ps1`/`app.cmd` (org naming standard: purpose-generic names, never tool-named). Launchers resolve portable PS7 (`config\powershell.ini`) → installed PS7 → Windows PowerShell 5.1.

### Fixed

- UTF-8 BOM on the elevation module for the org global gate (PowerShell 5.1 misreads non-ASCII without BOM).

## [0.3.0] - 2026-12-17

### Changed

- **Three-pane TUI rewrite:** dashboard, Allowed Apps audit, Folder Scan & Bulk Add, Blocked Events, Protected Folders, Backups, and Safety Policy now render on the org three-pane design — framed title bar (app/version + view, PS/READY|READ-ONLY right), aligned actions/list pane beside a wrapped, colorized DETAILS & STATUS pane, a CONSOLE pane tailing scan/audit/results output, and a framed segmented hint bar. Frames draw once per view+size with content-only updates on navigation (no flicker, no full redraws); pane text is inset from borders; the terminal is never auto-maximized and fits terminal or cmd windows as-is. New `src/UI/Frame.psm1` carries the shared frame primitives adapted to this project's Theme glyphs; confirmation and text-input dialogs render in-pane (buffered editor replaces loose `Read-Host` prompts); Defender threat-scan results stream into the console pane instead of loose writes. View logic, SafetyScanner/Core engines, key handling, and all return shapes are unchanged.

### Fixed

- Shared frame denoiser: plugin-timings block exit now terminates at its footer line, so real output following the block is no longer swallowed.
- **Windows PowerShell 5.1 parsing:** UTF-8 BOMs added to the new frame/control scripts (and Theme). Without a BOM, 5.1 ANSI-decodes UTF-8 literals and byte `0x91` in block glyphs becomes a smart quote that breaks string parsing (`Frame.psm1` AST parse); all scripts parse clean under real 5.1.

## [0.2.0] - 2026-12-11

### Changed
- **Two-pane TUI redesign**: cyan rounded title bar (app/version + view left, `PS x.y | READY`/`READ-ONLY` right), a sky-bordered action/list panel beside a gray DETAILS & STATUS panel (dashboard telemetry, or highlighted-item details with selection counts/filter and a compact progress bar), blue full-width cursor band, and a rounded segmented hint footer — in the Portable Utility Manager style, mapped to the HELIX gradient palette (sky `#38BDF8`, indigo `#818CF8`, crimson `#F43F5E`). Borders use rounded line glyphs in UTF-8 and solid block elements in OEM codepages so they render solid in every console font, with UTF-8 output forced by the Start scripts/launchers. This `Theme`/`Controls` pattern is the shared HELIX Origin console TUI design for future TUIs. Investigated using Pi (`@earendil-works/pi-tui`, TypeScript) natively and rejected it: Pi is an AI coding agent, not a PowerShell TUI, and adopting it would require a Node/TypeScript rewrite.
- **Modular INI config (HELIX TUI standard):** Safety Policy now persists to project-root `config/policy.ini` (one key per scanner rule/feature, hand-editable) instead of AppData `policy.json`, which remains a read-only legacy fallback. Backups/logs stay in AppData. Release zips now stage the `config/` folder. List paging aligned: Left/Right arrows jump one page alongside PgUp/PgDn.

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
