================================================================================
  WINDOWS CFA MANAGER — Packaged Release Guide
  Publisher : HELIX Origin (https://www.helix-origin.club/)
  Repository: https://github.com/HELIX-Origin-Dev/windows-cfa-manager
  Online Docs: https://windows-cfa-manager.helix-origin.club/
  License   : MIT License (see LICENSE)
================================================================================

1. OVERVIEW
--------------------------------------------------------------------------------
Windows CFA Manager is a compact PowerShell 5.1 & 7+ TUI (and headless CLI)
for safely bulk-managing the Windows Defender Controlled Folder Access (CFA)
Allowed Applications whitelist.

Instead of adding apps one file at a time through Windows Security, you can:
  - Audit every currently whitelisted app and clean stale/risky entries in bulk
  - Recursively scan folders and safely bulk-add legitimate executables
  - Review recent Defender CFA block events (Event IDs 1123 & 1124)
  - Manage custom CFA Protected Folders and switch CFA modes (Block/Audit/Off)
  - Create and restore automatic JSON snapshots before every change

2. SYSTEM REQUIREMENTS
--------------------------------------------------------------------------------
  - Windows 10 (1709+) or Windows 11 with Microsoft Defender Antivirus
  - Windows PowerShell 5.1 (built-in) or PowerShell 7+ (pwsh)
  - Standard User : Read-only inspection, folder scans, audits, JSON backups
  - Administrator : Required to add/remove CFA whitelist entries or change mode

3. QUICK START
--------------------------------------------------------------------------------
Interactive TUI:
  1. Extract this release archive to any permanent folder (e.g. C:\Tools\CFA).
  2. Double-click "app.cmd"
     (or run ".\app.ps1" from PowerShell 5.1 or PowerShell 7+).
  3. If started without Admin privileges, the TUI opens safely in READ-ONLY
     mode. Press [E] on the Dashboard to relaunch elevated via UAC.

4. TUI KEYBOARD CONTROLS
--------------------------------------------------------------------------------
  Up / Down     : Move highlight
  PgUp / PgDn   : Scroll one page
  Home / End    : Jump to first / last item
  Space         : Toggle selection on current row
  A / N         : Select all eligible items / Clear selection
  /             : Live substring search filter (Enter to keep, Esc to clear)
  Enter         : Execute primary action (with confirmation prompt)
  E             : Elevate to Administrator (Dashboard)
  X             : Bulk-clean MISSING/BLOCKED entries (Allowed Apps view)
  S             : Run Defender MpCmdRun threat scan (Folder Scan view)
  Esc / Q       : Back / Quit

5. MULTI-LAYER SAFETY SCANNER
--------------------------------------------------------------------------------
Every executable is classified before it can be whitelisted:

  [SAFE   ] Green   - Valid signed PE .exe in a protected path (pre-selected)
  [CAUTION] Yellow  - Unsigned binary or parent folder writable by non-admins
  [HIGH   ] Magenta - Updater / installer / crash-handler filename heuristic
  [BLOCKED] Red     - HARD-BLOCKED (cannot be selected in bulk add):
                      * 40+ LOLBins & script hosts (cmd, powershell, pwsh,
                        powershell_ise, wscript, cscript, mshta, rundll32,
                        regsvr32, certutil, bitsadmin, python, node, etc.)
                      * Non-.exe files, zero-byte files, invalid PE MZ headers
                      * Volatile locations (%TEMP%, Downloads, Recycle.Bin)
                      * UNC network shares & removable USB drives
                      * Tampered/untrusted Authenticode signatures
                      * Executables flagged by Defender MpCmdRun scan

6. HEADLESS CLI USAGE
--------------------------------------------------------------------------------
  Audit currently whitelisted CFA apps:
    .\app.ps1 -Audit
    .\app.ps1 -Audit -Json

  Dry-run scanning a folder without changing Defender settings:
    .\app.ps1 -ScanFolder "C:\Program Files\MyApp" -AutoAllow -WhatIf

  Scan with Windows Defender MpCmdRun and auto-allow SAFE apps (Admin):
    .\app.ps1 -ScanFolder "C:\Program Files\MyApp" -RunDefenderScan -AutoAllow

  Save a timestamped JSON snapshot of current CFA configuration:
    .\app.ps1 -Backup

7. DATA & BACKUP LOCATIONS
--------------------------------------------------------------------------------
  Policy Config : %APPDATA%\HELIX Origin\Windows CFA Manager\policy.json
  JSON Backups  : %LOCALAPPDATA%\HELIX Origin\Windows CFA Manager\Backups\
  Logs          : %LOCALAPPDATA%\HELIX Origin\Windows CFA Manager\Logs\

  Automatic JSON backups are created prior to every bulk modification when
  AutoBackupBeforeChanges is enabled (default: ON).

================================================================================
  Copyright (c) 2026 HELIX Origin — Released under the MIT License
================================================================================
