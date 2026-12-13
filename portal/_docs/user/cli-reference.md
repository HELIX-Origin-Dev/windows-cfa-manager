---
title: "Headless CLI & Automation"
description: "In addition to the interactive TUI, Start-CfaManager.ps1 supports non-interactive switches for audits, scheduled tasks, and scripted workstation provisioning."
slug: "user/cli-reference"
category: "User"
weight: 4
---

In addition to the interactive TUI, `Start-CfaManager.ps1` supports non-interactive switches for audits, scheduled tasks, and scripted workstation provisioning.

```mermaid
flowchart LR
    Mode{"Switch"} -->|"-Audit"| Audit["Audit whitelist<br/>vs SafetyScanner"]
    Mode -->|"-ScanFolder"| Scan["Discover .exe candidates<br/>skip already-whitelisted"]
    Scan --> Classify["SafetyScanner verdicts"]
    Classify -->|"-AutoAllow"| Allow{"Verdict SAFE?<br/>(+ -IncludeHighRisk)"}
    Allow -->|yes| Add["Add to CFA whitelist<br/>(Admin required)"]
    Allow -->|no| Skip["Leave out<br/>(BLOCKED never auto-allowed)"]
    Scan -->|"-RunDefenderScan"| Mp["MpCmdRun custom scan<br/>on candidates"]
    Mp --> Classify
    Mode -->|"-Backup"| Snap["Timestamped JSON snapshot"]
    Mode -->|"-WhatIf"| Sim["Simulate -AutoAllow<br/>no Defender changes"]
```

> [!WARNING]
> `-AutoAllow` without `-WhatIf` changes real Defender preferences and requires elevation (omit `-NoElevate` so the script can prompt). `BLOCKED` verdicts are **never** auto-allowed, even with `-IncludeHighRisk` — that flag only admits `CAUTION`/`HIGH`.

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
