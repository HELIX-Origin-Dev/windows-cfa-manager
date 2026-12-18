---
title: "Backups, Restore & Policy"
description: "Whenever AutoBackupBeforeChanges is enabled (on by default), every bulk add, bulk remove, or snapshot restore writes a JSON backup before modifying Windows Defender:"
slug: "user/backups-and-policy"
category: "User"
weight: 5
---

## Automatic JSON Snapshots

Whenever `AutoBackupBeforeChanges` is enabled (on by default), every bulk add, bulk remove, or snapshot restore writes a JSON backup before modifying Windows Defender:

```text
%LOCALAPPDATA%\HELIX Origin\Windows CFA Manager\Backups\cfa-backup-YYYYMMDD-HHmmss-<label>.json
```

Each snapshot stores:

```json
{
  "schemaVersion": 1,
  "createdAt": "2026-12-09T12:00:00.0000000+00:00",
  "label": "pre-add",
  "modeCode": 1,
  "modeLabel": "Enabled (Block)",
  "allowedApps": [
    "C:\\Program Files\\Example\\app.exe"
  ],
  "protectedFolders": []
}
```

## Restoring a Snapshot

Open **[5] Backups & Snapshot Restore** from the Dashboard, select any saved snapshot, and confirm. Before restoring, Windows CFA Manager takes an additional `pre-restore` snapshot so even a restore can be rolled back.

## Safety Policy (`config/cfamanager.ini`)

User policy overrides are persisted in the modular INI config at project-root `config\cfamanager.ini` (a legacy `%APPDATA%\HELIX Origin\Windows CFA Manager\policy.json` is still read as a fallback under INI values) and can be toggled inside **[6] Safety Policy & CFA Protection Mode**:

| Option | Default | Effect |
| --- | --- | --- |
| `BlockLolbins` | `true` | Hard-blocks 40+ known LOLBins and script hosts. |
| `BlockTempAndDownloads` | `true` | Hard-blocks executables in Temp, Downloads, and Recycle Bin paths. |
| `BlockNetworkAndRemovable` | `true` | Hard-blocks UNC network shares and removable USB drives. |
| `RequirePeHeader` | `true` | Requires valid PE `MZ` bytes and minimum file length (`>= 64` bytes). |
| `FlagUnsignedAsHighRisk` | `false` | Elevates unsigned binaries from `CAUTION` to `HIGH`. |
| `FlagWritableParentDir` | `true` | Flags binaries whose parent directory grants non-admin atomic write ACLs. |
| `ExcludeUpdaterNames` | `true` | Flags updater, installer, uninstaller, and crash-reporter filenames as `HIGH`. |
| `AutoBackupBeforeChanges` | `true` | Writes a JSON snapshot prior to every whitelist mutation. |
| `ScanRecursiveMaxDepth` | `4` | Maximum directory depth during recursive folder scans. |
