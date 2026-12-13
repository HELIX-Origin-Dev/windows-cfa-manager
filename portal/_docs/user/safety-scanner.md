---
title: "Safety Scanner & Risk Tiers"
description: "Because whitelisting a dangerous executable in Controlled Folder Access lets that process modify protected documents without restriction, Windows CFA Manager evaluates every"
slug: "user/safety-scanner"
category: "User"
weight: 3
---

Because whitelisting a dangerous executable in Controlled Folder Access lets that process modify protected documents without restriction, **Windows CFA Manager** evaluates every candidate through a multi-layer `SafetyScanner` pipeline before allowing selection.

```mermaid
flowchart TD
    A["Candidate File Path"] --> B{"Exists & .exe?"}
    B -- No --> X["BLOCKED"]
    B -- Yes --> C{"LOLBin / Script Host?"}
    C -- Yes --> X
    C -- No --> D{"UNC / Removable / Temp / Downloads?"}
    D -- Yes --> X
    D -- No --> E{"Valid PE MZ Header?"}
    E -- No --> X
    E -- Yes --> F{"Authenticode Signature"}
    F -- "HashMismatch / NotTrusted" --> X
    F -- "NotSigned / Other" --> G["CAUTION or HIGH"]
    F -- "Valid" --> H{"Updater Pattern or Writable Parent ACL?"}
    H -- "Updater/Installer" --> I["HIGH"]
    H -- "Writable Parent" --> J["CAUTION"]
    H -- "Clean" --> K["SAFE (Pre-selected)"]
```

## Risk Tier Reference

| Tier | Color | Pre-Selected | Selectable in Bulk Add | Meaning |
| --- | --- | --- | --- | --- |
| `SAFE` | Green | Yes | Yes | Valid signed PE `.exe` in a protected location with no red flags. |
| `CAUTION` | Yellow | No | Yes | Unsigned binary (default policy) or parent directory writable by standard users. |
| `HIGH` | Magenta | No | Yes | Matches installer/updater/crash-handler heuristics, or unsigned when `FlagUnsignedAsHighRisk` is enabled. |
| `BLOCKED` | Red | No | **No (hard-blocked)** | LOLBin/interpreter, non-`.exe`, missing file, invalid PE header, volatile Temp/Downloads path, UNC/removable drive, tampered signature, or Defender threat. |

## Hard-Blocked Categories

- **LOLBins & Script Interpreters (40+):** `cmd.exe`, `powershell.exe`, `powershell_ise.exe`, `pwsh.exe`, `wscript.exe`, `cscript.exe`, `mshta.exe`, `rundll32.exe`, `regsvr32.exe`, `certutil.exe`, `bitsadmin.exe`, `msiexec.exe`, `schtasks.exe`, `wmic.exe`, `reg.exe`, `python.exe`, `node.exe`, `java.exe`, `bash.exe`, `wsl.exe`, and others.
- **Volatile Locations:** `%TEMP%`, `%TMP%`, `AppData\Local\Temp`, `Downloads`, `$Recycle.Bin`, and browser cache paths.
- **Untrusted Storage:** Network UNC paths (`\\server\share\...`), mapped network drives, and removable USB media.
- **Malformed Binaries:** Non-`.exe` extensions, zero-byte files, or files lacking the PE `MZ` header (`0x4D 0x5A`).
- **Tampered Signatures:** Binaries reporting `HashMismatch` or `NotTrusted` from `Get-AuthenticodeSignature`.

## Optional Defender Threat Scan (`MpCmdRun`)

Press `[S]` inside **Folder Scan** (or pass `-RunDefenderScan` in CLI mode) to invoke `MpCmdRun.exe -Scan -ScanType 3 -DisableRemediation` on candidate executables. Any binary returning exit code `2` (threat detected) is immediately promoted to `BLOCKED`.
