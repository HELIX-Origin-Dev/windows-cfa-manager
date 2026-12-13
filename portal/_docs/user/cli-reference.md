---
title: "Headless CLI & Automation"
description: "In addition to the interactive TUI, Start-CfaManager.ps1 supports non-interactive switches for audits, scheduled tasks, and scripted workstation provisioning."
slug: "user/cli-reference"
category: "User"
weight: 4
---

In addition to the interactive TUI, `Start-CfaManager.ps1` supports non-interactive switches for audits, scheduled tasks, and scripted workstation provisioning.

## Parameters

| Parameter | Type | Description |
| --- | --- | --- |
| `-Audit` | Switch | Audits all currently whitelisted CFA apps against `SafetyScanner`. |
| `-ScanFolder <Path>` | String | Recursively scans `<Path>` for `.exe` candidates and prints safety verdicts. |
| `-AutoAllow` | Switch | Used with `-ScanFolder`. Adds `SAFE` executables to the CFA whitelist (requires Admin). |
| `-IncludeHighRisk` | Switch | Used with `-ScanFolder -AutoAllow`. Also includes `CAUTION` and `HIGH` candidates (`BLOCKED` is never auto-allowed). |
| `-RunDefenderScan` | Switch | Runs Windows Defender `MpCmdRun.exe` custom scan on non-blocked candidates during `-ScanFolder`. |
| `-Backup` | Switch | Creates a timestamped JSON snapshot of current CFA settings. |
| `-WhatIf` | Switch | Simulates `-AutoAllow` without modifying Defender preferences. |
| `-Json` | Switch | Formats `-Audit`, `-ScanFolder`, or `-Backup` output as JSON. |
| `-NoElevate` | Switch | Runs strictly in the current privilege context without elevation prompts. |

## Examples

### Audit Existing Whitelist (JSON)

```powershell
.\Start-CfaManager.ps1 -Audit -Json | Out-File cfa-audit.json -Encoding UTF8
```

### Dry-Run a Folder Scan

```powershell
.\Start-CfaManager.ps1 -ScanFolder "C:\Program Files\MyStudio" -AutoAllow -WhatIf
```

### Scan with Defender + Auto-Whitelist Safe Apps (Elevated)

```powershell
.\Start-CfaManager.ps1 -ScanFolder "C:\Program Files\MyStudio" -RunDefenderScan -AutoAllow
```

### Create a Pre-Maintenance Backup

```powershell
.\Start-CfaManager.ps1 -Backup
```
