---
title: "Windows CFA Manager Documentation"
description: "User and developer documentation for Windows CFA Manager — compact PowerShell 5.1 & 7+ TUI and CLI for safely bulk-managing Windows Defender Controlled Folder Access."
permalink: /
layout: docs
book: docs
modal: false
hero:
  eyebrow: HELIX Origin • Documentation
  title: "Windows CFA Manager"
  lead: "Windows CFA Manager is a compact, keyboard-driven PowerShell 5.1 & 7+ TUI and CLI built by HELIX Origin for safely bulk-managing Windows Defender Controlled Folder Access (CFA)."
  actions:
    - label: "Getting Started"
      url: /user/getting-started/
      style: primary
    - label: GitHub Repository
      url: https://github.com/HELIX-Origin-Dev/windows-cfa-manager
---

**Windows CFA Manager** is a compact, keyboard-driven **PowerShell 5.1 & 7+ TUI and CLI** built by **HELIX Origin** for safely bulk-managing **Windows Defender Controlled Folder Access (CFA)**.

Windows Security requires adding allowed applications one file at a time. When setting up a game library, development toolchain, or creative suite, that single-file workflow is slow and error-prone. Windows CFA Manager lets you scan folders, inspect Defender block events (`1123` / `1124`), audit stale entries, and apply bulk changes—while enforcing a strict multi-layer **Safety Scanner** so dangerous or volatile binaries never enter your whitelist.

```mermaid
flowchart LR
    Scan["Scan folder / audit whitelist"] --> Classify["Safety Scanner<br/>SAFE, CAUTION, HIGH, BLOCKED"]
    Classify --> Preview["Preview selection<br/>(only SAFE pre-selected)"]
    Preview --> Snap["Timestamped JSON snapshot<br/>to %LOCALAPPDATA%"]
    Snap --> Apply["Apply CFA changes<br/>(allow app / bulk clean)"]
    Apply --> Verify["Verify against Defender<br/>block events 1123 / 1124"]
```

![Windows CFA Manager TUI — three-pane dashboard](/assets/img/tui-preview.png)
## Core Capabilities

| Feature | Description |
| --- | --- |
| **Dual-Shell Native** | Zero-dependency PowerShell modules supporting both Windows PowerShell 5.1 and PowerShell 7+. |
| **Multi-Layer Safety Scanner** | Classifies every executable as `SAFE`, `CAUTION`, `HIGH`, or `BLOCKED` using LOLBin, PE header, Authenticode, ACL, volatile path, and optional `MpCmdRun` checks. |
| **Compact TUI** | High-density multi-select lists, live `/` search filtering, adaptive Unicode/ASCII glyphs, and one-key elevation (`E`). |
| **Event Log Recovery** | Surfaces Windows Defender Event IDs `1123` (Blocked) and `1124` (Audited) for fast whitelisting. |
| **Automatic Snapshots** | Saves timestamped JSON snapshots to `%LOCALAPPDATA%` before every modification with one-click restore. |
| **Headless CLI** | Scriptable `-Audit`, `-ScanFolder`, `-AutoAllow`, `-RunDefenderScan`, `-Backup`, `-WhatIf`, and `-Json` flags. |

## Where to Start

- **New users:** Start with [Getting Started](/user/getting-started/) and the [TUI Navigation & Views](/user/tui/) guide.
- **Security review:** Read [Safety Scanner & Risk Tiers](/user/safety-scanner/) to understand every guardrail.
- **Contributors:** See [Architecture & Modules](/developer/architecture/) and [PowerShell 5.1 & 7+ Standards](/developer/powershell-compatibility/).
