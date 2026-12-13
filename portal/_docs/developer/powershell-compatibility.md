---
title: "PowerShell 5.1 & 7+ Standards"
description: "Every script and module in Windows CFA Manager must run cleanly under both Windows PowerShell 5.1 ( Desktop ) and PowerShell 7+ ( Core )."
slug: "developer/powershell-compatibility"
category: "Developer"
weight: 7
---

Every script and module in Windows CFA Manager must run cleanly under both **Windows PowerShell 5.1 (`Desktop`)** and **PowerShell 7+ (`Core`)**.

## Syntax Rules

- **Strict Mode Everywhere:** Start every `.psm1` and `.ps1` file with `Set-StrictMode -Version Latest`.
- **Forbidden PS 7-Only Operators:** Never use `??`, `??=`, `?:`, `&&`, `||`, or `ForEach-Object -Parallel`. The test suite enforces this via `[System.Management.Automation.Language.Parser]::ParseFile` token inspection.
- **Explicit Array Wrapping:** Wrap pipeline/collection results with `@(...)` before reading `.Count` under `Set-StrictMode`.
- **Atomic ACL Bitmasks:** When checking `[System.Security.AccessControl.FileSystemRights]`, mask only atomic write bits (`WriteData`, `AppendData`, `DeleteSubdirectoriesAndFiles`, `ChangePermissions`, `TakeOwnership`). Never `-bor` composite masks like `Modify` or `FullControl`, which include `ReadAndExecute` / `Synchronize` bits and cause false positives on read-only folders like `C:\Windows`.
- **Unicode Fallback:** Detect UTF-8 console encoding (`[Console]::OutputEncoding.CodePage -eq 65001` or `$env:WT_SESSION`) in `Theme.psm1` and fall back to clean 7-bit ASCII box characters in legacy `conhost.exe`.
- **Reparse Point Safety:** Skip `[System.IO.FileAttributes]::ReparsePoint` directories during recursive scans so symlinks and junctions cannot trigger infinite traversal loops.

## Forbidden constructs

| Construct | PowerShell 5.1 | PowerShell 7+ | Rule instead |
| --- | --- | --- | --- |
| `&&` / `||` pipeline chains | ✗ parse error | ✓ | Sequence statements, or nest `if` blocks |
| `??` / `??=` null operators | ✗ parse error | ✓ | Explicit `$null` checks and assignment |
| Ternary `cond ? a : b` | ✗ parse error | ✓ | `if`/`else` assignment |
| `ForEach-Object -Parallel` | ✗ unavailable | ✓ | Sequential pipeline; parallelize only inside the dedicated background worker where the host is known |

> [!IMPORTANT]
> These are enforced mechanically: the test suite runs `[System.Management.Automation.Language.Parser]::ParseFile` token inspection over every script and module, so a PS7-only construct fails CI even when it runs cleanly on a developer's `pwsh`.

## Safety-critical shell rules

| Rule | Why |
| --- | --- |
| **Atomic ACL bitmasks only** (`WriteData`, `AppendData`, `DeleteSubdirectoriesAndFiles`, `ChangePermissions`, `TakeOwnership`) | Composite masks like `Modify`/`FullControl` include `ReadAndExecute`/`Synchronize` bits and false-positive on read-only folders such as `C:\Windows` |
| **Skip reparse points in recursive scans** | Symlinks/junctions otherwise cause infinite traversal loops (and scanning outside the intended root) |
| **Explicit `@(...)` wrapping** before `.Count` under `Set-StrictMode` | Pipeline results may be a scalar, `$null`, or an array depending on count — wrapping makes `.Count` deterministic |
| **UTF-8 detection before glyphs** | `Theme.psm1` checks `[Console]::OutputEncoding.CodePage -eq 65001` or `$env:WT_SESSION`, falling back to clean 7-bit ASCII boxes in legacy `conhost.exe` |
