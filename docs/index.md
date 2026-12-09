# Windows CFA Manager

**Windows CFA Manager** is a compact, keyboard-driven **PowerShell 5.1 & 7+ TUI and CLI** built by **HELIX Origin** for safely bulk-managing **Windows Defender Controlled Folder Access (CFA)**.

Windows Security requires adding allowed applications one file at a time. When setting up a game library, development toolchain, or creative suite, that single-file workflow is slow and error-prone. Windows CFA Manager lets you scan folders, inspect Defender block events (`1123` / `1124`), audit stale entries, and apply bulk changes—while enforcing a strict multi-layer **Safety Scanner** so dangerous or volatile binaries never enter your whitelist.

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

- **New users:** Start with [Getting Started](user/getting-started.md) and the [TUI Navigation & Views](user/tui-guide.md) guide.
- **Security review:** Read [Safety Scanner & Risk Tiers](user/safety-scanner.md) to understand every guardrail.
- **Contributors:** See [Architecture & Modules](developer/architecture.md) and [PowerShell 5.1 & 7+ Standards](developer/powershell-compatibility.md).
