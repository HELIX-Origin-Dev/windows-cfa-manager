# Security Policy

## Security Design Philosophy

Windows CFA Manager modifies **Windows Defender Controlled Folder Access (CFA)** whitelists, which directly govern which executables can write to protected user folders. Because whitelisting an unsafe or hijackable binary weakens ransomware protection, the built-in `SafetyScanner` enforces strict guardrails by default:

- **Hard-blocks LOLBins and script hosts** (`cmd.exe`, `powershell.exe`, `powershell_ise.exe`, `pwsh.exe`, `wscript.exe`, `cscript.exe`, `mshta.exe`, `rundll32.exe`, `regsvr32.exe`, `certutil.exe`, `bitsadmin.exe`, `python.exe`, `node.exe`, and more).
- **Hard-blocks non-`.exe` files and invalid PE headers** (missing `MZ` header or zero-byte files).
- **Hard-blocks volatile and untrusted paths** (`%TEMP%`, `Downloads`, `Recycle.Bin`, UNC network shares, removable drives).
- **Verifies Authenticode signatures** and hard-blocks tampered (`HashMismatch`) or untrusted (`NotTrusted`) binaries.
- **Flags world-writable parent folders** (atomic write ACL check) and installer/updater helper binaries.
- **Supports optional Windows Defender `MpCmdRun.exe` threat scanning** before whitelisting.
- **Automatically creates JSON backups** before mutating Defender preferences.

## Reporting a Vulnerability

If you discover a security flaw—such as a Safety Scanner bypass, ACL check false negative, or elevation vulnerability—please report it responsibly:

- Open a **Private Security Advisory** on [GitHub Security Advisories](https://github.com/HELIX-Origin-Dev/windows-cfa-manager/security/advisories/new).
- Do not publicly disclose bypasses before a fix is available.
- Include the Windows version, PowerShell version (`$PSVersionTable.PSVersion`), reproduction steps, and expected vs. actual Safety Scanner verdict.
