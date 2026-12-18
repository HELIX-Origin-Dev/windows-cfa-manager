<p align="center">
  <img src=".github/branding/banners/readme-banner-1280x320.png" alt="Windows CFA Manager Banner" width="100%" />
</p>

# Windows CFA Manager

<p>
  <a href="https://github.com/HELIX-Origin-Dev/windows-cfa-manager/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/HELIX-Origin-Dev/windows-cfa-manager/ci.yml?branch=main&amp;label=CI&amp;style=plastic&amp;labelColor=090b12" alt="CI" height="22" /></a>
  <a href="https://windows-cfa-manager.helix-origin.club/"><img src="https://img.shields.io/github/actions/workflow/status/HELIX-Origin-Dev/windows-cfa-manager/pages.yml?branch=main&amp;label=Docs&amp;style=plastic&amp;labelColor=090b12" alt="Docs" height="22" /></a>
  <a href="https://github.com/HELIX-Origin-Dev/windows-cfa-manager/releases"><img src="https://img.shields.io/github/v/release/HELIX-Origin-Dev/windows-cfa-manager?display_name=tag&amp;label=Release&amp;style=plastic&amp;labelColor=090b12&amp;color=f43f5e" alt="Release" height="22" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-38bdf8?style=plastic&amp;labelColor=090b12" alt="License: MIT" height="22" /></a>
</p>

A professional, compact **PowerShell 5.1 & 7+ TUI (and headless CLI)** by **HELIX Origin** for safely bulk-managing the **Windows Defender Controlled Folder Access (CFA)** whitelist.

Windows Security only lets you add CFA allowed apps one file at a time. **Windows CFA Manager** replaces that tedious flow with bulk folder scanning, Event Log (`1123` / `1124`) recovery, stale-entry cleanup, and automatic JSON backups—protected by a strict multi-layer **Safety Scanner** that blocks dangerous or volatile executables from ever weakening your ransomware shield.

- **Documentation:** [windows-cfa-manager.helix-origin.club](https://windows-cfa-manager.helix-origin.club/)
- **HELIX Origin Portal:** [www.helix-origin.club](https://www.helix-origin.club/)

---

## Key Features

- **Dual-Shell Compatible:** Runs natively on both **Windows PowerShell 5.1** and **PowerShell 7+** with zero third-party dependencies.
- **Compact Keyboard TUI:** Clean, high-density interface with adaptive Unicode/ASCII glyphs (Windows Terminal & legacy `conhost.exe`), live `/` search filtering, and `Space` / `A` / `N` multi-select controls.
- **Multi-Layer Safety Scanner (`SAFE` / `CAUTION` / `HIGH` / `BLOCKED`):**
  - Hard-blocks 40+ **LOLBins & script interpreters** (`cmd.exe`, `powershell.exe`, `powershell_ise.exe`, `pwsh.exe`, `wscript.exe`, `mshta.exe`, `rundll32.exe`, `regsvr32.exe`, `certutil.exe`, `python.exe`, `node.exe`, etc.).
  - Hard-blocks non-`.exe` files, zero-byte files, and binaries missing a valid **PE `MZ` header**.
  - Hard-blocks volatile paths (`%TEMP%`, `Downloads`, `Recycle.Bin`), **UNC network shares**, and **removable drives**.
  - Verifies **Authenticode digital signatures** (hard-blocks `HashMismatch` / `NotTrusted`) and checks parent directories for non-admin write ACLs.
  - Optional on-demand **Windows Defender `MpCmdRun.exe`** custom threat scan before whitelisting.
- **Blocked Events Recovery (`1123` / `1124`):** Reads Windows Defender Operational logs to surface recently blocked apps for fast, safety-checked whitelisting.
- **Safe Rollback:** Automatically saves JSON configuration snapshots in `%LOCALAPPDATA%\HELIX Origin\Windows CFA Manager\Backups` before every change.
- **Headless CLI Automation:** Scriptable `-Audit`, `-ScanFolder`, `-AutoAllow`, `-RunDefenderScan`, `-Backup`, `-WhatIf`, and `-Json` flags.

---

## Quick Start

### Launch Interactive TUI

Double-click `Start-CfaManager.cmd`, or run from PowerShell 5.1 / 7+:

```powershell
.\Start-CfaManager.ps1
```

> Without Administrator privileges, the TUI opens safely in **Read-Only** mode. Press `E` on the Dashboard to relaunch elevated via UAC.

### Headless CLI Examples

```powershell
# Audit all currently whitelisted CFA apps against Safety Scanner
.\Start-CfaManager.ps1 -Audit

# Scan an application folder without making changes
.\Start-CfaManager.ps1 -ScanFolder "C:\Program Files\MyApp" -WhatIf -AutoAllow

# Scan with Windows Defender MpCmdRun and export JSON report
.\Start-CfaManager.ps1 -ScanFolder "C:\Program Files\MyApp" -RunDefenderScan -Json

# Save a timestamped JSON snapshot of current CFA configuration
.\Start-CfaManager.ps1 -Backup
```

---

## Project Structure

```text
windows-cfa-manager/
├── Start-CfaManager.ps1          # Interactive TUI & headless CLI entrypoint
├── Start-CfaManager.cmd          # Double-click launcher (prefers pwsh, falls back to powershell)
├── src/
│   ├── Core/
│   │   ├── Config.psm1           # App metadata, modular config/policy.ini, AppData paths
│   │   ├── Elevation.psm1        # Admin check, Defender cmdlet & MpCmdRun discovery, UAC relaunch
│   │   └── CfaEngine.psm1        # Bulk CFA add/remove, protected folders, Event 1123/1124, backups
│   ├── Security/
│   │   └── SafetyScanner.psm1    # Multi-layer risk classifier & MpCmdRun threat scan wrapper
│   └── UI/
│       ├── Theme.psm1            # TUI glyphs (canonical standard), colors
│       ├── Frame.psm1            # Three-pane frame: boxes/bars/console, diff updates
│       ├── Controls.psm1         # Keyboard reader, multi-select list, folder picker, prompts
│       └── Views.psm1            # Dashboard and 6 interactive management views
├── tests/
│   ├── Run-Tests.ps1             # Modular test runner (-Filter targeted runs, -ListSuites)
│   ├── _harness.ps1              # Shared Assert-Test harness + module pre-imports
│   └── *.Tests.ps1               # Per-area suites (AST, imports, SafetyScanner, Config/Backups, Theme)
└── portal/                       # Obsidian-theme documentation site (source in portal/_docs/)
```

---

## Testing

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1

# Targeted suites only
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1 -Filter ConfigBackups
```

---

## License

MIT License — Copyright © 2026 **HELIX Origin**. See [LICENSE](LICENSE).
