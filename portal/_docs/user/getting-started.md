---
title: "Getting Started"
description: "Operating System: Windows 10 (1709+) or Windows 11 with Microsoft Defender Antivirus enabled. - Shell: Windows PowerShell 5.1 (built into Windows) or PowerShell 7+."
slug: "user/getting-started"
category: "User"
weight: 1
---

## Requirements

- **Operating System:** Windows 10 (1709+) or Windows 11 with **Microsoft Defender Antivirus** enabled.
- **Shell:** Windows PowerShell **5.1** (built into Windows) or **PowerShell 7+**.
- **Privileges:**
  - Standard user privileges allow **Read-Only** inspection, folder scanning, whitelist audits, and backups.
  - **Administrator privileges** are required to modify Controlled Folder Access allowed applications, protected folders, or protection mode.

> **Tamper Protection Note:** If Microsoft Defender Tamper Protection is enabled and managed by policy/Intune, certain mode toggles may require changes directly through Windows Security or Group Policy.

## Launching the TUI

### Option 1: Double-Click Launcher

Run `Start-CfaManager.cmd` from File Explorer or `cmd.exe`. It automatically prefers PowerShell 7 (`pwsh.exe`) when installed and falls back cleanly to Windows PowerShell 5.1 (`powershell.exe`).

### Option 2: PowerShell Terminal

```powershell
.\Start-CfaManager.ps1
```

If you launch without Administrator rights, the header displays `READ-ONLY` and the Dashboard offers `[E] Elevate Admin` to relaunch in an elevated console via UAC.

## Data Locations

Windows CFA Manager follows Windows application storage conventions:

| Purpose | Path |
| --- | --- |
| Safety Policy (`config/policy.ini`) | Project-root `config\policy.ini` (legacy AppData `policy.json` read as fallback) |
| Automatic & Manual Backups | `%LOCALAPPDATA%\HELIX Origin\Windows CFA Manager\Backups\` |
| Logs | `%LOCALAPPDATA%\HELIX Origin\Windows CFA Manager\Logs\` |
