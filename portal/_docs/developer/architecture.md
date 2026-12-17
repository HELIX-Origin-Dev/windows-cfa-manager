---
title: "Architecture & Modules"
description: "Windows CFA Manager is organized into decoupled, single-responsibility PowerShell modules (.psm1 ) imported in strict dependency order by Start-CfaManager.ps1."
slug: "developer/architecture"
category: "Developer"
weight: 6
---

Windows CFA Manager is organized into decoupled, single-responsibility PowerShell modules (`.psm1`) imported in strict dependency order by `Start-CfaManager.ps1`.

```mermaid
flowchart LR
    Entry["Start-CfaManager.ps1"] --> Config["Core/Config.psm1"]
    Entry --> Elev["Core/Elevation.psm1"]
    Entry --> Safety["Security/SafetyScanner.psm1"]
    Entry --> Engine["Core/CfaEngine.psm1"]
    Entry --> Theme["UI/Theme.psm1"]
    Entry --> Frame["UI/Frame.psm1"]
    Entry --> Controls["UI/Controls.psm1"]
    Entry --> Views["UI/Views.psm1"]
    Views --> Controls
    Views --> Frame
    Views --> Theme
    Views --> Engine
    Views --> Safety
    Views --> Elev
    Views --> Config
```

## Module Responsibilities

| Module | Path | Responsibilities |
| --- | --- | --- |
| **Config** | `src/Core/Config.psm1` | App metadata (`HELIX Origin`), modular INI config at project root `config/policy.ini` (legacy AppData `policy.json` fallback), AppData/LocalAppData dirs for backups/logs. |
| **Elevation** | `src/Core/Elevation.psm1` | Administrator token detection, Defender cmdlet availability check, `MpCmdRun.exe` discovery, and UAC `runas` relaunch preserving the active PowerShell binary (`pwsh` vs `powershell`). |
| **SafetyScanner** | `src/Security/SafetyScanner.psm1` | Multi-layer executable risk engine (`Test-CfaExecutableSafety`), recursive loop-safe folder scan (`Invoke-FolderExecutableScan`), atomic write ACL check (`Test-DirectoryWorldWritable`), and `MpCmdRun.exe` scan wrapper (`Invoke-DefenderThreatScan`). |
| **CfaEngine** | `src/Core/CfaEngine.psm1` | Defender CFA reads (`Get-CfaState`), batch + per-item fallback bulk add/remove, protected folders management, mode updates, Event Log `1123`/`1124` queries, and JSON backup/restore. |
| **Theme** | `src/UI/Theme.psm1` | Canonical glyph standard (adaptive Unicode/OEM/ASCII sets), safe console dimension reading, left/right string truncation, and risk colors. |
| **Frame** | `src/UI/Frame.psm1` | Three-pane rendering (framed title/console/bottom bars, aligned panes, content-diff updates, wrap/colorize/denoise helpers); glyphs via Theme + `ConvertTo-FrameGlyphs`. |
| **Controls** | `src/UI/Controls.psm1` | Keyboard reader, confirmation/input prompts, native WinForms folder picker, and flicker-free scrollable multi-select list (`Invoke-TuiMultiSelectList`). |
| **Views** | `src/UI/Views.psm1` | Dashboard loop (`Start-CfaTuiLoop`) and all 6 interactive management screens. |
