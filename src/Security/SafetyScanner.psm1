Set-StrictMode -Version Latest

# Living-off-the-Land binaries, script interpreters, and system shells that MUST NOT be whitelisted in CFA
$script:BlockedLolbinNames = @(
    'cmd.exe', 'powershell.exe', 'powershell_ise.exe', 'pwsh.exe', 'wscript.exe', 'cscript.exe',
    'mshta.exe', 'rundll32.exe', 'regsvr32.exe', 'certutil.exe', 'bitsadmin.exe',
    'msiexec.exe', 'schtasks.exe', 'wmic.exe', 'net.exe', 'net1.exe',
    'python.exe', 'pythonw.exe', 'python3.exe', 'py.exe', 'node.exe', 'deno.exe', 'bun.exe',
    'ruby.exe', 'perl.exe', 'php.exe', 'java.exe', 'javaw.exe',
    'bash.exe', 'sh.exe', 'wsl.exe', 'curl.exe', 'wget.exe', 'tar.exe', 'ftp.exe',
    'forfiles.exe', 'pcalua.exe', 'installutil.exe', 'msbuild.exe', 'csc.exe', 'vbc.exe',
    'regasm.exe', 'regsvcs.exe', 'cmstp.exe', 'odbcconf.exe', 'syncappvpublishingserver.exe',
    'hh.exe', 'ieexec.exe', 'control.exe', 'explorer.exe', 'conhost.exe'
)

$script:VolatilePathRegex = @(
    '\\temp\\',
    '\\tmp\\',
    '\\downloads\\',
    '\\\$recycle\.bin\\',
    '\\appdata\\local\\temp\\',
    '\\windows\\temp\\',
    '\\users\\public\\downloads\\',
    '\\inetcache\\',
    '\\cache\\',
    '\\windows\\tasks\\'
)

$script:UpdaterOrHelperRegex = @(
    '^unins\d*\.exe$',
    '^uninstall.*\.exe$',
    '^setup.*\.exe$',
    '^install.*\.exe$',
    '^updater.*\.exe$',
    '^elevate\.exe$',
    '^crashreporter.*\.exe$',
    '^unitycrashhandler.*\.exe$',
    '^vc_redist.*\.exe$',
    '^dxsetup\.exe$'
)

function Test-PeExecutableHeader {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath
    )

    try {
        $stream = [System.IO.File]::Open($FilePath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try {
            if ($stream.Length -lt 64) { return $false }
            $buf = New-Object byte[] 2
            $read = $stream.Read($buf, 0, 2)
            return ($read -eq 2 -and $buf[0] -eq 0x4D -and $buf[1] -eq 0x5A) # 'MZ'
        } finally {
            $stream.Dispose()
        }
    } catch {
        return $false
    }
}

function Test-DirectoryWorldWritable {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$DirectoryPath
    )

    try {
        $acl = Get-Acl -LiteralPath $DirectoryPath -ErrorAction Stop
        # Use atomic write bits only (never composite Modify/FullControl, which include Read/Synchronize bits)
        $writeMask = [int]([System.Security.AccessControl.FileSystemRights]::WriteData) -bor
                     [int]([System.Security.AccessControl.FileSystemRights]::AppendData) -bor
                     [int]([System.Security.AccessControl.FileSystemRights]::DeleteSubdirectoriesAndFiles) -bor
                     [int]([System.Security.AccessControl.FileSystemRights]::ChangePermissions) -bor
                     [int]([System.Security.AccessControl.FileSystemRights]::TakeOwnership)

        foreach ($rule in $acl.Access) {
            if ($rule.AccessControlType -ne [System.Security.AccessControl.AccessControlType]::Allow) { continue }
            if (($rule.PropagationFlags -band [System.Security.AccessControl.PropagationFlags]::InheritOnly) -ne 0) { continue }
            $id = $rule.IdentityReference.Value
            if ($id -match '^(Everyone|BUILTIN\\Users|NT AUTHORITY\\Authenticated Users)$') {
                if (([int]$rule.FileSystemRights -band $writeMask) -ne 0) {
                    return $true
                }
            }
        }
        return $false
    } catch {
        return $false
    }
}

function Get-ExecutableSignatureInfo {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath
    )

    try {
        $sig = Get-AuthenticodeSignature -LiteralPath $FilePath -ErrorAction Stop
        $subject = ''
        if ($sig.SignerCertificate -and $sig.SignerCertificate.Subject) {
            $m = [regex]::Match($sig.SignerCertificate.Subject, 'CN=([^,]+)')
            $subject = if ($m.Success) { $m.Groups[1].Value.Trim('"') } else { $sig.SignerCertificate.Subject }
        }
        return [pscustomobject]@{
            Status    = $sig.Status.ToString()
            Publisher = $subject
            IsValid   = ($sig.Status -eq 'Valid')
            IsSigned  = ($null -ne $sig.SignerCertificate)
        }
    } catch {
        return [pscustomobject]@{
            Status    = 'CheckFailed'
            Publisher = ''
            IsValid   = $false
            IsSigned  = $false
        }
    }
}

function Test-CfaExecutableSafety {
    <#
    .SYNOPSIS
      Evaluates a candidate executable against multi-layer CFA safety rules and returns a structured risk verdict.
      Risk levels: SAFE, CAUTION, HIGH, BLOCKED.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,
        [psobject]$Policy
    )

    if (-not $Policy) {
        $Policy = [pscustomobject]@{
            BlockLolbins             = $true
            BlockTempAndDownloads    = $true
            BlockNetworkAndRemovable = $true
            RequirePeHeader          = $true
            FlagUnsignedAsHighRisk   = $false
            FlagWritableParentDir    = $true
            ExcludeUpdaterNames      = $true
        }
    }

    $reasons = New-Object System.Collections.Generic.List[string]
    $risk = 'SAFE'

    $normalized = $Path.Trim().Trim('"')
    $exists = $false
    $item = $null
    try {
        if (Test-Path -LiteralPath $normalized -PathType Leaf) {
            $item = Get-Item -LiteralPath $normalized -ErrorAction Stop
            $normalized = $item.FullName
            $exists = $true
        }
    } catch {
        $exists = $false
    }

    $fileName = if ($item) { $item.Name } else { [System.IO.Path]::GetFileName($normalized) }
    $fileLower = $fileName.ToLowerInvariant()
    $extLower = [System.IO.Path]::GetExtension($fileLower)
    $pathLower = $normalized.ToLowerInvariant()

    # 1. File existence & extension checks
    if (-not $exists) {
        $risk = 'BLOCKED'
        $reasons.Add('File does not exist on disk (missing or stale path).')
    }

    if ($extLower -ne '.exe') {
        $risk = 'BLOCKED'
        $reasons.Add("Unsupported file extension '$extLower' (CFA only accepts native .exe files).")
    }

    # 2. LOLBin / Interpreter hard block
    if ($Policy.BlockLolbins -and ($script:BlockedLolbinNames -contains $fileLower)) {
        $risk = 'BLOCKED'
        $reasons.Add("Blocked system shell / script interpreter / LOLBin ($fileName).")
    }

    # 3. Network UNC / Removable drive checks
    if ($Policy.BlockNetworkAndRemovable) {
        if ($normalized.StartsWith('\\')) {
            $risk = 'BLOCKED'
            $reasons.Add('Network UNC paths are unsafe for CFA whitelisting.')
        } elseif ($normalized.Length -ge 2 -and $normalized[1] -eq ':') {
            try {
                $driveRoot = $normalized.Substring(0, 3)
                $driveInfo = New-Object System.IO.DriveInfo($driveRoot)
                if ($driveInfo.DriveType -eq [System.IO.DriveType]::Removable -or $driveInfo.DriveType -eq [System.IO.DriveType]::Network) {
                    $risk = 'BLOCKED'
                    $reasons.Add("Executable resides on a $($driveInfo.DriveType) drive ($driveRoot).")
                }
            } catch {
                # ignore drive inspection error
            }
        }
    }

    # 4. Volatile / drop-zone directory check
    if ($Policy.BlockTempAndDownloads) {
        foreach ($rx in $script:VolatilePathRegex) {
            if ($pathLower -match $rx) {
                $risk = 'BLOCKED'
                $reasons.Add('Located in a volatile or download/temp folder.')
                break
            }
        }
    }

    # 5. PE Header validation
    $sizeBytes = 0L
    $isValidPe = $false
    if ($exists -and $item) {
        $sizeBytes = $item.Length
        if ($sizeBytes -le 0) {
            $risk = 'BLOCKED'
            $reasons.Add('Zero-byte file.')
        } elseif ($extLower -eq '.exe') {
            $isValidPe = Test-PeExecutableHeader -FilePath $normalized
            if ($Policy.RequirePeHeader -and (-not $isValidPe)) {
                $risk = 'BLOCKED'
                $reasons.Add('Invalid PE executable header (missing MZ signature).')
            }
        }
    }

    # 6. Updater / installer / crash handler pattern check
    if ($Policy.ExcludeUpdaterNames) {
        foreach ($urx in $script:UpdaterOrHelperRegex) {
            if ($fileLower -match $urx) {
                if ($risk -eq 'SAFE' -or $risk -eq 'CAUTION') { $risk = 'HIGH' }
                $reasons.Add('Looks like an installer, uninstaller, updater, or crash helper.')
                break
            }
        }
    }

    # 7. Authenticode signature verification
    $sigInfo = [pscustomobject]@{ Status = 'Skipped'; Publisher = ''; IsValid = $false; IsSigned = $false }
    if ($exists -and $extLower -eq '.exe') {
        $sigInfo = Get-ExecutableSignatureInfo -FilePath $normalized
        if ($sigInfo.Status -eq 'HashMismatch' -or $sigInfo.Status -eq 'NotTrusted') {
            $risk = 'BLOCKED'
            $reasons.Add("Tampered or untrusted Authenticode signature ($($sigInfo.Status)).")
        } elseif ($sigInfo.Status -eq 'NotSigned') {
            if ($Policy.FlagUnsignedAsHighRisk) {
                if ($risk -eq 'SAFE' -or $risk -eq 'CAUTION') { $risk = 'HIGH' }
            } else {
                if ($risk -eq 'SAFE') { $risk = 'CAUTION' }
            }
            $reasons.Add('Executable is unsigned (no Authenticode signature).')
        } elseif (-not $sigInfo.IsValid) {
            if ($risk -eq 'SAFE') { $risk = 'CAUTION' }
            $reasons.Add("Authenticode status: $($sigInfo.Status).")
        }
    }

    # 8. Parent directory writeability check (DLL/binary hijack risk)
    $worldWritable = $false
    if ($exists -and $Policy.FlagWritableParentDir) {
        $parentDir = [System.IO.Path]::GetDirectoryName($normalized)
        if ($parentDir -and (Test-DirectoryWorldWritable -DirectoryPath $parentDir)) {
            $worldWritable = $true
            if ($risk -eq 'SAFE') { $risk = 'CAUTION' }
            $reasons.Add('Parent folder is writable by standard users / Everyone.')
        }
    }

    if ($reasons.Count -eq 0) {
        $reasons.Add("Valid signed PE executable ($($sigInfo.Publisher)).")
    }

    return [pscustomobject]@{
        Path          = $normalized
        FileName      = $fileName
        Exists        = $exists
        IsValidPe     = $isValidPe
        SizeBytes     = $sizeBytes
        RiskLevel     = $risk
        Signature     = $sigInfo.Status
        Publisher     = $sigInfo.Publisher
        WorldWritable = $worldWritable
        CanAllow      = ($risk -ne 'BLOCKED')
        DefaultSelect = ($risk -eq 'SAFE')
        Reasons       = $reasons.ToArray()
        SummaryReason = ($reasons -join ' ')
    }
}

function Invoke-FolderExecutableScan {
    <#
    .SYNOPSIS
      Scans a directory for .exe candidates and returns SafetyScanner verdicts sorted safest-first.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [Alias('RootFolder')]
        [string]$DirectoryPath,
        [int]$MaxDepth = 4,
        [psobject]$Policy,
        [string[]]$AlreadyAllowed = @()
    )

    if (-not (Test-Path -LiteralPath $DirectoryPath -PathType Container)) {
        throw "Directory not found: $DirectoryPath"
    }

    $allowedSet = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($a in $AlreadyAllowed) {
        if ($a) { $null = $allowedSet.Add($a.Trim()) }
    }

    $results = New-Object System.Collections.Generic.List[psobject]
    $queue = New-Object 'System.Collections.Generic.Queue[psobject]'
    $queue.Enqueue([pscustomobject]@{ Dir = (Resolve-Path -LiteralPath $DirectoryPath).Path; Depth = 0 })

    while ($queue.Count -gt 0) {
        $node = $queue.Dequeue()
        $entries = @()
        try {
            $entries = @(Get-ChildItem -LiteralPath $node.Dir -Force -ErrorAction SilentlyContinue)
        } catch {
            continue
        }

        foreach ($entry in $entries) {
            if ($entry.PSIsContainer) {
                # Skip symlinks/reparse points to avoid infinite recursion loops
                if (($entry.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
                if ($node.Depth -lt $MaxDepth) {
                    $queue.Enqueue([pscustomobject]@{ Dir = $entry.FullName; Depth = ($node.Depth + 1) })
                }
            } elseif ($entry.Extension -ieq '.exe') {
                if ($allowedSet.Contains($entry.FullName)) { continue }
                $verdict = Test-CfaExecutableSafety -Path $entry.FullName -Policy $Policy
                $results.Add($verdict)
            }
        }
    }

    $rankMap = @{ 'SAFE' = 0; 'CAUTION' = 1; 'HIGH' = 2; 'BLOCKED' = 3 }
    return @($results | Sort-Object @{ Expression = { $rankMap[$_.RiskLevel] } }, FileName)
}

function Invoke-DefenderThreatScan {
    <#
    .SYNOPSIS
      Runs an on-demand Windows Defender custom scan (MpCmdRun.exe -Scan -ScanType 3) on a single file.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,
        [Parameter(Mandatory = $true)]
        [string]$MpCmdRunPath
    )

    if (-not (Test-Path -LiteralPath $MpCmdRunPath)) {
        return [pscustomobject]@{ Clean = $false; ExitCode = -1; Message = 'MpCmdRun.exe not found.' }
    }
    try {
        $proc = Start-Process -FilePath $MpCmdRunPath `
            -ArgumentList @('-Scan', '-ScanType', '3', '-File', "`"$FilePath`"", '-DisableRemediation') `
            -NoNewWindow -Wait -PassThru -ErrorAction Stop
        if ($proc.ExitCode -eq 0) {
            return [pscustomobject]@{ Clean = $true; ExitCode = 0; Message = 'No threats detected by Windows Defender.' }
        } elseif ($proc.ExitCode -eq 2) {
            return [pscustomobject]@{ Clean = $false; ExitCode = 2; Message = 'THREAT DETECTED by Windows Defender!' }
        } else {
            return [pscustomobject]@{ Clean = $false; ExitCode = $proc.ExitCode; Message = "Defender scan exited with code $($proc.ExitCode)." }
        }
    } catch {
        return [pscustomobject]@{ Clean = $false; ExitCode = -1; Message = $_.Exception.Message }
    }
}

Export-ModuleMember -Function @(
    'Test-PeExecutableHeader',
    'Test-DirectoryWorldWritable',
    'Get-ExecutableSignatureInfo',
    'Test-CfaExecutableSafety',
    'Invoke-FolderExecutableScan',
    'Invoke-DefenderThreatScan'
)
