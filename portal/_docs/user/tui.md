---
title: "The TUI"
description: "The interactive TUI is designed to fit cleanly inside compact terminal windows (Windows Terminal, PowerShell console, or legacy conhost.exe ) without visual clutter."
slug: "user/tui"
category: "User"
weight: 2
---

The interactive TUI is designed to fit cleanly inside compact terminal windows (Windows Terminal, PowerShell console, or legacy `conhost.exe`) without visual clutter.

## Layout

![Windows CFA Manager TUI — three-pane dashboard](/assets/img/tui-preview.png)

The TUI uses the three-pane layout shared by HELIX Origin console tools (reuse this `Theme`/`Frame`/`Controls` pattern):

- **Title bar:** a full-width rounded bar with the app name/version and current view (left) and environment (`PS x.y | READY`/`READ-ONLY`) on the right.
- **Three panes:** a sky-bordered list/action panel (left) beside a gray **DETAILS & STATUS** panel (right), with a wide **CONSOLE** pane below tailing output and results — dashboard telemetry, or for list views the highlighted item's details, selection counts/filter, and a compact selection progress bar. The highlighted row is marked with the cursor glyph inside the list panel. Frames render once and update in place (no flicker), and the window is never auto-maximized — the layout fits terminal/cmd windows as they are.
- **Bottom bar:** a framed hint bar directly under the console pane, with segmented `[Key] Label` hints in sky/gray.

Borders use rounded line glyphs in UTF-8 and solid block elements in OEM codepages so they render as solid lines in every console font; the Start scripts/launchers force UTF-8 output.

![Windows CFA Manager TUI — three-pane dashboard](/assets/img/tui-preview.png)

```mermaid
flowchart TD
    Dash["Dashboard"] --> Audit["[1] Allowed Apps<br/>bulk manage + safety audit"]
    Dash --> Scan["[2] Folder Scan<br/>safe bulk add"]
    Dash --> Events["[3] Block Events 1123/1124<br/>review + bulk-allow"]
    Dash --> Folders["[4] Protected Folders<br/>add / bulk-remove"]
    Dash --> Backups["[5] Backups & Restore<br/>JSON snapshots"]
    Dash --> Policy["[6] Safety Policy<br/>checks + CFA mode"]
    Audit -->|"X: clean MISSING/BLOCKED<br/>(after automatic backup)"| Dash
    Scan -->|"S: MpCmdRun scan,<br/>then add SAFE"| Dash
    Events -->|"bulk-allow legitimate"| Dash
```

## Keybindings

Every list view shares the same compact keyboard layout:

| Key | Action |
| --- | --- |
| `Up` / `Down` | Move cursor one row |
| `PgUp` / `PgDn` | Jump one page |
| `Left` / `Right` | Jump one page (lists are sized to fit the pane; arrows page through them) |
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

   > [!TIP]
   > The backup-before-clean behavior is deliberate: `[X]` snapshots first, so a bulk clean gone wrong is one restore away in view `[5]`.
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
   - Toggle individual `SafetyScanner` checks (saved to `config/policy.ini`) or switch CFA between **Enabled (Block)**, **Audit Only**, and **Disabled**.
