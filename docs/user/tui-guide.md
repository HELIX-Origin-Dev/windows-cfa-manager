# TUI Navigation & Views

The interactive TUI is designed to fit cleanly inside compact terminal windows (Windows Terminal, PowerShell console, or legacy `conhost.exe`) without visual clutter.

## Global Multi-Select Controls

Every list view shares the same compact keyboard layout:

| Key | Action |
| --- | --- |
| `Up` / `Down` | Move cursor one row |
| `PgUp` / `PgDn` | Jump one page |
| `Home` / `End` | Jump to top or bottom |
| `Space` | Toggle selection on the highlighted row |
| `A` / `N` | Select all eligible items / Clear selection |
| `/` | Live substring search filter (press `Enter` to keep, `Esc` to clear) |
| `Enter` | Execute primary action (with confirmation prompt) |
| `Esc` / `Q` | Return to Dashboard (or quit from Dashboard) |

## Dashboard Views

1. **`[1]` Allowed Apps — Bulk Manage & Safety Audit**
   - Audits every currently whitelisted executable in Defender against the `SafetyScanner`.
   - Highlights `MISSING` (deleted/moved apps) and `BLOCKED` (unsafe binaries) clearly.
   - Press `[X]` to one-step clean all `MISSING` and `BLOCKED` entries after an automatic JSON backup.
2. **`[2]` Folder Scan — Safe Bulk Add**
   - Pick a folder via the native Windows folder dialog or type a path.
   - Recursively discovers `.exe` files (skipping reparse points to prevent loops), skips already-whitelisted apps, and pre-selects only `SAFE` binaries.
   - Press `[S]` to run an on-demand **Windows Defender `MpCmdRun.exe`** custom threat scan on all candidate binaries before adding them.
3. **`[3]` Recent CFA Blocked Events (`1123` / `1124`)**
   - Queries `Microsoft-Windows-Windows Defender/Operational` for recent Controlled Folder Access block (`1123`) and audit (`1124`) events.
   - Runs every blocked executable through `SafetyScanner` so you can safely bulk-allow legitimate programs while keeping suspicious ones blocked.
4. **`[4]` Protected Folders Manager**
   - Lists custom protected directories and lets you add or bulk-remove folders.
5. **`[5]` Backups & Snapshot Restore**
   - Create manual JSON snapshots or restore any previous automatic/manual snapshot.
6. **`[6]` Safety Policy & CFA Protection Mode**
   - Toggle individual `SafetyScanner` checks (saved to `policy.json`) or switch CFA between **Enabled (Block)**, **Audit Only**, and **Disabled**.
