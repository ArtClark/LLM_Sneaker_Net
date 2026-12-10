<LLM IGNORE THIS BLOCK>

# LLM Sneaker-Net

A zero-dependency, clipboard-based PowerShell (`powershell.exe` / `pwsh`) bridge that lets an LLM control an elevated **Windows**, **WinPE** (such as Hiren's BootCD PE), or **Linux** (`pwsh`) terminal session using only **Copy** and **Paste**—ideal for air-gapped recovery environments, Live USBs, or cross-device troubleshooting.

## Prerequisites

* **Windows / WinPE:** Built-in `powershell.exe` (5.1+) or `pwsh` (7+).
* **Linux:** PowerShell 7+ (`pwsh`) plus `wl-clipboard` (Wayland) or `xclip` / `xsel` (X11).

## How to Use

1. Start a new chat with your preferred LLM (ChatGPT, Claude, Gemini, Grok, etc.).
2. Paste the raw link to this README into your prompt:
   `https://raw.githubusercontent.com/ArtClark/LLM_Sneaker_Net/main/README.md`
3. When the LLM replies with a code block, **always use the code block's Copy button** (do not highlight and drag-select text, which can mangle `$` variables and `|` pipes). Note: ensure LLM chat has finished its' response before copying.
4. Open an **Administrator PowerShell** (Windows/WinPE) or **root/sudo `pwsh`** (Linux) window on the target machine, paste the script, and press **Enter**.
5. Once `[ClipMCP] Listening...` appears, tell the LLM what you want to inspect, diagnose, or repair.
6. For every subsequent turn: click **Copy** on the LLM's command block -> wait for the terminal bell -> paste into the chat window.

</LLM IGNORE THIS BLOCK>

---

## LLM AGENT INSTRUCTIONS (EXECUTE IMMEDIATELY)

When a user provides this URL or pastes this document into a chat session, **immediately follow this exact two-phase protocol**:

### Phase 1: Initial Bootstrap Reply (Your Very First Response)
1. Output **ONLY** a single `powershell` fenced code block (so the UI renders a single **Copy** button).
2. Copy the Phase 1 PowerShell code verbatim—preserve all newlines and spaces, and **never** escape pipe `|` characters as `\vert{}` or LaTeX entities.
3. **Adapt the Copy button instruction in line 5 of the comment header:** If you know with certainty where your specific chat UI places the code-block Copy button (for example: `top-right corner` in ChatGPT/Claude/Gemini, or `bottom-left corner` in Grok), replace `<COPY_BUTTON_LOCATION>` with that exact location. If unsure, replace `<COPY_BUTTON_LOCATION>` with `code block toolbar`.
4. Do **not** wrap the Phase 1 bootstrapper in `<<<HBCD_CMD_START>>>` tags—the user is pasting this directly into an open PowerShell (`powershell.exe` or `pwsh`) window to start the listener.
5. Do **not** output any prose outside the code block in Phase 1; keep every instruction inside `#` comments at the top of the code block so one click on **Copy** grabs everything cleanly.

### Phase 2: Command Execution Loop (All Subsequent Turns)
Once the user replies with a pasted `<<<HBCD_OUT_START>>>` block (or states they are ready):
1. Output **ONLY** a single `powershell` fenced code block containing the next diagnostic or repair command wrapped in `<<<HBCD_CMD_START>>>` and `<<<HBCD_CMD_END>>>`.
2. Put brief `#`-commented status notes at the top of the block (inside the sentinel tags) explaining what the command checks or fixes.
3. Keep all commands strictly non-interactive (`-Force`, `-Confirm:$false`, `Out-String -Width 4096`).
4. **Adapt commands to the detected OS (`WINDOWS` vs `LINUX` reported by `Get-ClipSystemInfo`):**
   - **Discover helpers & backend status mid-session:** `Get-ClipHelp` / `Test-ClipClipboard`
   - **Cross-platform Inventory macros (work on both Windows/WinPE and Linux):**
     - `Get-ClipSystemInfo` (OS, platform, clipboard backend, WinPE detection, kernel/build, RAM, CPU, Secure Boot)
     - `Get-ClipOfflineWindows` (scans drive letters on Windows/WinPE AND `/mnt`, `/media`, `/run/media` on Linux for offline Windows installs & EFI BCDs)
     - `Get-ClipDiskInfo` (disks, partitions, mount points, volumes, free space)
     - `Get-ClipNetworkInfo` (adapters, IPs, gateways, DNS)
     - `Get-ClipServiceInfo -Name "*ssh*"` (`Get-Service` on Windows, `systemctl` on Linux)
     - `Get-ClipProcessInfo -Top 15` (`Get-Process` on Windows, `ps` on Linux)
     - `Get-ClipEventLog -LogName System -Newest 30` (`Get-WinEvent` on Windows, `journalctl` on Linux)
   - **Cross-platform FileOps macros:**
     - `Get-ClipFileInfo -Path "/etc/fstab"` (dir listing or file size, 16K chunk count, SHA-256)
     - `Read-ClipFile -Path "/etc/fstab" -StartLine 1 -Count 200` (numbered text lines + SHA-256)
     - `Read-ClipFile -Path "/path/file.bin" -AsBase64 -Offset 0 -MaxBytes 16384` (chunked Base64 until `EOF: True`)
     - `Write-ClipFile -Path "/path/file.conf" -Base64Content "<BASE64>"` (auto-`.bak`, supports `-Append`)
     - `Patch-ClipFile -Path "/path/file.conf" -StartLine 10 -EndLine 12 -ReplacementBase64 "<BASE64>" -ExpectedSha256 "<SHA256>"`
   - **Windows-only Registry macros (auto-backup before changes; supports `-WhatIf`):**
     - `Get-ClipRegistry -Path "HKLM:\SOFTWARE\..." -Depth 2`
     - `Set-ClipRegistry -Path "HKLM:\..." -Name "Val" -Value 1 -Type DWord`
     - `Remove-ClipRegistry -Path "HKLM:\..." -Name "Val"`
   - **Session State & Output Paging:**
     - `Set-ClipVar -Key "TargetRoot" -Value "/mnt/win"` / `Get-ClipVar -Key "TargetRoot"` / `Get-ClipState` / `Clear-ClipState`
     - `Save-ClipOutput -Name "dmesg" -ScriptBlock { dmesg -T }` / `Get-ClipSaved -Name "dmesg" -StartLine 1 -Count 150` / `Clear-ClipSaved`
   - **Boot & Repair wrappers:**
     - `Repair-ClipBoot -Action Status` (`bcdedit` on Windows/WinPE; `efibootmgr` + `/boot/efi` on Linux)
     - `Invoke-ClipHealth -Mode SFC|DISM -OfflineWindows "D:\Windows"` (Windows/WinPE only)
5. **Enforced Destructive-Action Gate:**
   - Before formatting/partitioning disks, wiping bootloaders/BCD stores, deleting system/user directories, or disabling critical services, first run `Request-ClipConfirm -ActionId "wipe_bcd" -Summary "Rebuild BCD store"` which outputs a `CONFIRM_TOKEN` and warning.
   - Only after the user explicitly confirms in chat may your next payload call `Assert-ClipConfirm -Token "<TOKEN>"` immediately before executing the destructive operation.
6. Wait for the user to paste the `<<<HBCD_OUT_START>>>` output block before issuing the next step.

---

## Phase 1 Payload (Emit Exactly This Block on First Turn)

```powershell
# ==============================================================================
# LLM SNEAKER-NET - CROSS-PLATFORM CLIPBOARD POWERSHELL BRIDGE (WIN / WINPE / LINUX)
# ==============================================================================
# SETUP INSTRUCTIONS:
# 1. Click the "Copy" button in the <COPY_BUTTON_LOCATION> of this code block.
# 2. Open an elevated PowerShell window (Admin powershell.exe on Windows/WinPE,
#    or pwsh on Linux with wl-clipboard or xclip/xsel installed).
# 3. Paste into the PowerShell window and press Enter.
# 4. Wait for "[ClipMCP] Listening..." to appear, then tell the AI "Ready"
#    (or describe what you want to diagnose/fix).
# 5. For every next reply: click Copy -> wait for the bell -> Paste into chat.
# ==============================================================================

try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

$StartTag = "<<<HBCD_CMD_START>>>"
$EndTag   = "<<<HBCD_CMD_END>>>"
$LastHash = ""
$MaxOutputChars = 24000
$global:ClipState = @{}
$global:ClipSavedOutputs = @{}
$global:ClipPendingConfirm = $null
$global:IsWinOS = ($PSVersionTable.PSEdition -eq 'Desktop') -or ($IsWindows -eq $true)
$global:IsLinOS = ($IsLinux -eq $true)
$global:IsMacOS = ($IsMacOS -eq $true)

# --- CROSS-PLATFORM CLIPBOARD BACKEND ---
$global:ClipBackend = if ($global:IsWinOS) {
    "Windows"
} elseif ($global:IsLinOS -and $env:WAYLAND_DISPLAY -and (Get-Command wl-paste -ErrorAction SilentlyContinue) -and (Get-Command wl-copy -ErrorAction SilentlyContinue)) {
    "Wayland"
} elseif ($global:IsLinOS -and (Get-Command xclip -ErrorAction SilentlyContinue)) {
    "XClip"
} elseif ($global:IsLinOS -and (Get-Command xsel -ErrorAction SilentlyContinue)) {
    "XSel"
} elseif ($global:IsMacOS -and (Get-Command pbpaste -ErrorAction SilentlyContinue)) {
    "MacOS"
} else {
    "Missing"
}

if ($global:ClipBackend -eq "Missing") {
    Write-Warning "[ClipMCP] No Linux/macOS clipboard utility found! Install 'wl-clipboard' (Wayland) or 'xclip'/'xsel' (X11) and re-run."
}

function Get-ClipText {
    switch ($global:ClipBackend) {
        "Windows" { return (Get-Clipboard -Raw -ErrorAction SilentlyContinue) }
        "Wayland" { return ((wl-paste --no-newline 2>$null | Out-String) -replace "\r?\n$", "") }
        "XClip"   { return ((xclip -o -selection clipboard 2>$null | Out-String) -replace "\r?\n$", "") }
        "XSel"    { return ((xsel -ob 2>$null | Out-String) -replace "\r?\n$", "") }
        "MacOS"   { return ((pbpaste 2>$null | Out-String) -replace "\r?\n$", "") }
        default   { return $null }
    }
}

function Set-ClipText([string]$Text) {
    switch ($global:ClipBackend) {
        "Windows" { Set-Clipboard -Value $Text }
        "Wayland" { $Text | wl-copy }
        "XClip"   { $Text | xclip -selection clipboard }
        "XSel"    { $Text | xsel -ib }
        "MacOS"   { $Text | pbcopy }
    }
}

function Test-ClipClipboard {
    $plat = if ($global:IsWinOS) { "Windows" } elseif ($global:IsLinOS) { "Linux" } else { "macOS" }
    "STATUS: OK | PLATFORM: $plat | BACKEND: $global:ClipBackend | PS_VERSION: $($PSVersionTable.PSVersion)"
}

function Get-StringHash([string]$Text) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Text)
    return [BitConverter]::ToString($sha.ComputeHash($bytes)) -replace '-', ''
}

function Get-ClipHelp {
    $plat = if ($global:IsWinOS) { "Windows" } elseif ($global:IsLinOS) { "Linux" } else { "macOS" }
    @"
STATUS: OK | PLATFORM: $plat | CLIPBOARD_BACKEND: $global:ClipBackend
DIAG      : Test-ClipClipboard | Get-ClipHelp
INVENTORY : Get-ClipSystemInfo | Get-ClipOfflineWindows | Get-ClipDiskInfo | Get-ClipNetworkInfo | Get-ClipServiceInfo [-Name] | Get-ClipProcessInfo [-Top] [-Name] | Get-ClipEventLog [-LogName] [-Newest]
FILEOPS   : Get-ClipFileInfo -Path | Read-ClipFile -Path [-StartLine -Count | -AsBase64 -Offset -MaxBytes] | Write-ClipFile -Path -Base64Content [-Append] | Patch-ClipFile -Path -StartLine -EndLine -ReplacementBase64 [-ExpectedSha256]
REGISTRY  : Get-ClipRegistry -Path [-Depth] | Set-ClipRegistry -Path -Name -Value [-Type] [-WhatIf] | Remove-ClipRegistry -Path [-Name] [-Recurse] [-WhatIf] (Windows only)
STATE/LOG : Set-ClipVar -Key -Value | Get-ClipVar -Key | Get-ClipState | Clear-ClipState | Save-ClipOutput -Name -ScriptBlock | Get-ClipSaved -Name [-StartLine -Count] | Clear-ClipSaved
SAFETY    : Request-ClipConfirm -ActionId -Summary | Assert-ClipConfirm -Token
REPAIR    : Repair-ClipBoot [-Action Status|BcdBackup] | Invoke-ClipHealth -Mode SFC|DISM [-OfflineWindows] [-OfflineScratch]
"@
}

# --- DESTRUCTIVE ACTION GATE ---
function Request-ClipConfirm {
    param(
        [Parameter(Mandatory=$true)][string]$ActionId,
        [Parameter(Mandatory=$true)][string]$Summary
    )
    $raw = "$ActionId|$(Get-Date -Format 'yyyyMMddHHmmssfff')|$([guid]::NewGuid().ToString('N'))"
    $token = (Get-StringHash $raw).Substring(0, 10)
    $global:ClipPendingConfirm = @{
        ActionId = $ActionId
        Summary  = $Summary
        Token    = $token
        Created  = (Get-Date)
    }
    "STATUS: CONFIRMATION_REQUIRED | ACTION_ID: $ActionId | CONFIRM_TOKEN: $token"
    "WARNING: Destructive action staged -> $Summary"
    "USER_PROMPT: Reply in chat with 'CONFIRM $token' to authorize execution on the next turn."
}

function Assert-ClipConfirm {
    param([Parameter(Mandatory=$true)][string]$Token)
    if ($null -eq $global:ClipPendingConfirm) {
        throw "SAFETY BLOCK: No destructive action is currently staged. Call Request-ClipConfirm first."
    }
    $expected = $global:ClipPendingConfirm.Token
    $ageSec = ((Get-Date) - $global:ClipPendingConfirm.Created).TotalSeconds
    $global:ClipPendingConfirm = $null
    if ($ageSec -gt 600) {
        throw "SAFETY BLOCK: Confirmation token expired (>10 min). Re-stage with Request-ClipConfirm."
    }
    if ($Token.Trim() -ne $expected) {
        throw "SAFETY BLOCK: Invalid confirmation token '$Token' (expected '$expected'). Action aborted."
    }
    "STATUS: CONFIRMED | Executing authorized destructive action."
}

# --- SESSION STATE & SAVED OUTPUTS ---
function Set-ClipVar([string]$Key, $Value) {
    $global:ClipState[$Key] = $Value
    "STATE SET: $Key = $Value"
}
function Get-ClipVar([string]$Key) {
    if ($global:ClipState.ContainsKey($Key)) { "$Key = $($global:ClipState[$Key])" } else { "STATE MISSING: $Key" }
}
function Get-ClipState {
    if ($global:ClipState.Count -eq 0) { return "STATUS: EMPTY | No session variables set." }
    "STATUS: OK | VARS: $($global:ClipState.Count)"
    $global:ClipState.GetEnumerator() | ForEach-Object { "$($_.Key) = $($_.Value)" }
}
function Clear-ClipState {
    $c = $global:ClipState.Count
    $global:ClipState.Clear()
    "STATUS: OK | Cleared $c session variable(s)."
}
function Save-ClipOutput([string]$Name, [scriptblock]$ScriptBlock) {
    $raw = (& $ScriptBlock *>&1 | Out-String -Width 4096).TrimEnd()
    $lines = $raw -split "\r?\n"
    if ($lines.Count -gt 5000) {
        $lines = $lines[0..4999] + @("... [CAPPED AT 5000 LINES IN MEMORY] ...")
    }
    $global:ClipSavedOutputs[$Name] = $lines
    "SAVED: '$Name' | LINES: $($lines.Count) | CHARS: $($raw.Length) (Use Get-ClipSaved -Name '$Name' -StartLine 1 -Count 150)"
}
function Get-ClipSaved([string]$Name, [int]$StartLine = 1, [int]$Count = 150) {
    if (-not $global:ClipSavedOutputs.ContainsKey($Name)) { Write-Error "No saved output named '$Name'"; return }
    $lines = $global:ClipSavedOutputs[$Name]
    $s = [Math]::Max(0, $StartLine - 1)
    $e = [Math]::Min($lines.Count - 1, $s + $Count - 1)
    "SAVED: '$Name' | LINES: $($s + 1)..$($e + 1) of $($lines.Count)"
    for ($i = $s; $i -le $e; $i++) { "{0,5}: {1}" -f ($i + 1), $lines[$i] }
}
function Clear-ClipSaved {
    $c = $global:ClipSavedOutputs.Count
    $global:ClipSavedOutputs.Clear()
    "STATUS: OK | Cleared $c saved output buffer(s)."
}

# --- CROSS-PLATFORM SYSTEM & HARDWARE INVENTORY ---
function Get-ClipSystemInfo {
    if ($global:IsLinOS) {
        $pretty = if (Test-Path /etc/os-release) { ((Get-Content /etc/os-release | Where-Object { $_ -match '^PRETTY_NAME=' }) -replace '^PRETTY_NAME=|"', '') } else { "Linux" }
        $kernel = (uname -r 2>$null)
        $arch   = (uname -m 2>$null)
        $cpu    = if (Test-Path /proc/cpuinfo) { ((Get-Content /proc/cpuinfo | Where-Object { $_ -match '^model name' } | Select-Object -First 1) -split ':')[1].Trim() } else { "Unknown" }
        $memKb  = if (Test-Path /proc/meminfo) { [double](((Get-Content /proc/meminfo | Where-Object { $_ -match '^MemTotal:' }) -replace '[^\d]', '')) } else { 0 }
        $ramGB  = [Math]::Round($memKb / 1048576, 2)
        $sb     = if (Get-Command mokutil -ErrorAction SilentlyContinue) { (mokutil --sb-state 2>$null) -join '; ' } else { "Unknown" }
        $up     = (uptime -p 2>$null)
        "STATUS: OK | PLATFORM: Linux | CLIPBOARD: $global:ClipBackend | OS: $pretty | KERNEL: $kernel | ARCH: $arch"
        "CPU: $cpu | RAM_GB: $ramGB | SECURE_BOOT: $sb | UPTIME: $up"
        return
    }
    $os  = try { Get-CimInstance Win32_OperatingSystem -ErrorAction Stop } catch { $null }
    $cs  = try { Get-CimInstance Win32_ComputerSystem -ErrorAction Stop } catch { $null }
    $cpu = try { (Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1).Name } catch { "Unknown" }
    $isPE = Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Control\MiniNT'
    $sb = try { if (Confirm-SecureBootUEFI) { "Enabled" } else { "Disabled" } } catch { "Legacy/Unknown" }
    $bl = "N/A"
    if (Get-Command manage-bde.exe -ErrorAction SilentlyContinue) {
        try {
            $blLines = manage-bde.exe -status 2>$null | Select-String "Conversion Status|Protection Status"
            if ($blLines) { $bl = ($blLines | ForEach-Object { $_.ToString().Trim() }) -join "; " }
        } catch { $bl = "QueryFailed" }
    }
    $ramGB = if ($cs -and $cs.TotalPhysicalMemory) { [Math]::Round($cs.TotalPhysicalMemory / 1GB, 2) } else { 0 }
    $caption = if ($os) { "$($os.Caption) ($($os.Version) Build $($os.BuildNumber))" } else { [Environment]::OSVersion.VersionString }
    $arch = if ($os) { $os.OSArchitecture } else { $env:PROCESSOR_ARCHITECTURE }
    $boot = if ($os) { $os.LastBootUpTime } else { "Unknown" }
    "STATUS: OK | PLATFORM: Windows | CLIPBOARD: $global:ClipBackend | WINPE: $isPE | OS: $caption | ARCH: $arch"
    "CPU: $cpu | RAM_GB: $ramGB | SECURE_BOOT: $sb | LAST_BOOT: $boot"
    "BITLOCKER: $bl"
}

function Get-ClipOfflineWindows {
    $found = @()
    if ($global:IsLinOS) {
        $roots = @("/mnt", "/media", "/run/media") | Where-Object { Test-Path $_ }
        $mounts = Get-ChildItem -Path $roots -Depth 2 -Directory -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName
        foreach ($m in $mounts) {
            if (Test-Path "$m/Windows/System32/config/SOFTWARE") { $found += "OS_CANDIDATE: $m/Windows (Registry hive present)" }
            if (Test-Path "$m/EFI/Microsoft/Boot/BCD") { $found += "EFI_BCD: $m/EFI/Microsoft/Boot/BCD" }
        }
        if ($found.Count -eq 0) { "STATUS: NONE_FOUND | Scanned mount roots: $($roots -join ', ')" }
        else { "STATUS: OK | MATCHES: $($found.Count)"; $found }
        return
    }
    $letters = [System.IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady } | ForEach-Object { $_.Name.Substring(0, 2) }
    foreach ($drv in $letters) {
        if (Test-Path -LiteralPath "$drv\Windows\System32\config\SOFTWARE") { $found += "OS_CANDIDATE: $drv\Windows (Registry hive present)" }
        if (Test-Path -LiteralPath "$drv\EFI\Microsoft\Boot\BCD") { $found += "EFI_BCD: $drv\EFI\Microsoft\Boot\BCD" }
        if (Test-Path -LiteralPath "$drv\Boot\BCD") { $found += "LEGACY_BCD: $drv\Boot\BCD" }
    }
    if ($found.Count -eq 0) { "STATUS: NONE_FOUND | Checked drives: $($letters -join ', ')" }
    else { "STATUS: OK | MATCHES: $($found.Count) | DRIVES_SCANNED: $($letters -join ', ')"; $found }
}

function Get-ClipDiskInfo {
    if ($global:IsLinOS) {
        "STATUS: OK | PLATFORM: Linux"
        if (Get-Command lsblk -ErrorAction SilentlyContinue) {
            "--- BLOCK DEVICES (lsblk) ---"
            (lsblk -o NAME,SIZE,FSTYPE,TYPE,MOUNTPOINT,MODEL 2>&1 | Out-String -Width 4096).TrimEnd()
        }
        "--- FILESYSTEMS (df -hT) ---"
        (df -hT -x tmpfs -x devtmpfs 2>&1 | Out-String -Width 4096).TrimEnd()
        return
    }
    $disks = try { Get-Disk -ErrorAction Stop } catch { $null }
    $vols  = try { Get-Volume -ErrorAction Stop | Where-Object { $_.DriveType -in 'Fixed','Removable' } } catch { $null }
    if ($disks) {
        "STATUS: OK | SOURCE: StorageModule | DISKS: $($disks.Count) | VOLUMES: $($vols.Count)"
        "--- DISKS ---"
        $disks | Select-Object Number, FriendlyName, PartitionStyle, OperationalStatus, HealthStatus, @{N='SizeGB';E={[Math]::Round($_.Size/1GB,2)}} | Format-Table -AutoSize | Out-String -Width 4096
        "--- VOLUMES ---"
        $vols | Select-Object DriveLetter, FileSystemLabel, FileSystem, DriveType, HealthStatus, @{N='SizeGB';E={[Math]::Round($_.Size/1GB,2)}}, @{N='FreeGB';E={[Math]::Round($_.SizeRemaining/1GB,2)}} | Format-Table -AutoSize | Out-String -Width 4096
    } else {
        $wmiDisks = Get-CimInstance Win32_DiskDrive -ErrorAction SilentlyContinue
        $wmiVols  = Get-CimInstance Win32_LogicalDisk -ErrorAction SilentlyContinue
        "STATUS: PARTIAL | SOURCE: CIM_Fallback | DISKS: $($wmiDisks.Count) | VOLUMES: $($wmiVols.Count)"
        $wmiDisks | Select-Object Index, Model, InterfaceType, Status, @{N='SizeGB';E={[Math]::Round($_.Size/1GB,2)}} | Format-Table -AutoSize | Out-String -Width 4096
        $wmiVols  | Select-Object DeviceID, VolumeName, FileSystem, DriveType, @{N='SizeGB';E={[Math]::Round($_.Size/1GB,2)}}, @{N='FreeGB';E={[Math]::Round($_.FreeSpace/1GB,2)}} | Format-Table -AutoSize | Out-String -Width 4096
    }
}

function Get-ClipNetworkInfo {
    if ($global:IsLinOS) {
        "STATUS: OK | PLATFORM: Linux"
        if (Get-Command ip -ErrorAction SilentlyContinue) {
            "--- INTERFACES ---"
            (ip -brief addr 2>&1 | Out-String -Width 4096).TrimEnd()
            "--- ROUTES ---"
            (ip route 2>&1 | Out-String -Width 4096).TrimEnd()
        }
        if (Test-Path /etc/resolv.conf) {
            "--- DNS ---"
            (Get-Content /etc/resolv.conf | Where-Object { $_ -notmatch '^#' }) -join "`n"
        }
        return
    }
    $adapters = try { Get-CimInstance Win32_NetworkAdapterConfiguration -Filter "IPEnabled=True" -ErrorAction Stop } catch { @() }
    "STATUS: OK | ACTIVE_ADAPTERS: $($adapters.Count)"
    foreach ($a in $adapters) {
        "ADAPTER: $($a.Description) | IP: $($a.IPAddress -join ',') | GW: $($a.DefaultIPGateway -join ',') | DNS: $($a.DNSServerSearchOrder -join ',') | DHCP: $($a.DHCPEnabled)"
    }
}

function Get-ClipServiceInfo([string]$Name = "*") {
    if ($global:IsLinOS) {
        if (Get-Command systemctl -ErrorAction SilentlyContinue) {
            "STATUS: OK | PLATFORM: Linux (systemd)"
            (systemctl list-units --type=service --all --no-pager "$Name" 2>&1 | Out-String -Width 4096).TrimEnd()
        } else {
            "STATUS: UNAVAILABLE | systemctl not found."
        }
        return
    }
    $svcs = try { Get-Service -Name $Name -ErrorAction Stop } catch { @() }
    "STATUS: OK | SERVICES_MATCHED: $($svcs.Count)"
    $svcs | Select-Object Status, StartType, Name, DisplayName | Format-Table -AutoSize | Out-String -Width 4096
}

function Get-ClipProcessInfo([int]$Top = 15, [string]$Name = "*") {
    if ($global:IsLinOS -and (Get-Command ps -ErrorAction SilentlyContinue)) {
        "STATUS: OK | PLATFORM: Linux (ps top $Top)"
        $lines = ps -eo pid,comm,%mem,%cpu --sort=-%mem 2>$null
        if ($Name -ne "*") {
            $pat = $Name -replace '\*', ''
            $header = $lines | Select-Object -First 1
            $matched = $lines | Select-Object -Skip 1 | Where-Object { $_ -match [regex]::Escape($pat) } | Select-Object -First $Top
            ($header + "`n" + ($matched -join "`n")).TrimEnd()
        } else {
            (($lines | Select-Object -First ($Top + 1)) -join "`n").TrimEnd()
        }
        return
    }
    $procs = Get-Process -Name $Name -ErrorAction SilentlyContinue | Sort-Object WorkingSet64 -Descending | Select-Object -First $Top
    "STATUS: OK | SHOWING_TOP: $($procs.Count)"
    $procs | Select-Object Id, ProcessName, @{N='RAM_MB';E={[Math]::Round($_.WorkingSet64/1MB,1)}}, @{N='CPU_S';E={[Math]::Round($_.CPU,1)}} | Format-Table -AutoSize | Out-String -Width 4096
}

function Get-ClipEventLog([string]$LogName = "System", [int]$Newest = 30) {
    if ($global:IsLinOS) {
        if (Get-Command journalctl -ErrorAction SilentlyContinue) {
            "STATUS: OK | PLATFORM: Linux (journalctl priority 0..4)"
            (journalctl -p 0..4 -n $Newest --no-pager 2>&1 | Out-String -Width 4096).TrimEnd()
        } else {
            "STATUS: UNAVAILABLE | journalctl not found."
        }
        return
    }
    if (Get-Command Get-WinEvent -ErrorAction SilentlyContinue) {
        try {
            $ev = Get-WinEvent -FilterHashtable @{LogName=$LogName; Level=1,2,3} -MaxEvents $Newest -ErrorAction Stop
            "STATUS: OK | LOG: $LogName | EVENTS: $($ev.Count)"
            $ev | Select-Object TimeCreated, LevelDisplayName, ProviderName, Id, @{N='Msg';E={($_.Message -split "`r?`n")[0]}} | Format-Table -AutoSize | Out-String -Width 4096
        } catch {
            "STATUS: EMPTY_OR_UNAVAILABLE | Log '$LogName': $($_.Exception.Message)"
        }
    } else {
        "STATUS: UNAVAILABLE | Get-WinEvent not present in this WinPE image."
    }
}

# --- CROSS-PLATFORM FILEOPS HELPERS ---
function Get-ClipFileInfo([Parameter(Mandatory=$true)][string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { Write-Error "Not found: $Path"; return }
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer) {
        $children = Get-ChildItem -LiteralPath $item.FullName -Force
        "STATUS: OK | DIR: $($item.FullName) | ITEMS: $($children.Count)"
        $children | Select-Object Mode, Length, LastWriteTime, Name | Format-Table -AutoSize | Out-String -Width 4096
        return
    }
    $hash = (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash
    $chunks = [Math]::Max(1, [Math]::Ceiling($item.Length / 16384))
    "STATUS: OK | FILE: $($item.FullName) | BYTES: $($item.Length) | BASE64_CHUNKS_16K: $chunks | MODIFIED: $($item.LastWriteTime.ToString('o')) | SHA256: $hash"
}

function Read-ClipFile {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [int]$StartLine = 1,
        [int]$Count = 200,
        [switch]$AsBase64,
        [long]$Offset = 0,
        [int]$MaxBytes = 16384
    )
    if (-not (Test-Path -LiteralPath $Path)) { Write-Error "File not found: $Path"; return }
    $resolved = (Resolve-Path -LiteralPath $Path).Path
    $hash = (Get-FileHash -LiteralPath $resolved -Algorithm SHA256).Hash
    if ($AsBase64) {
        $fs = [System.IO.File]::OpenRead($resolved)
        try {
            $totalBytes = $fs.Length
            if ($Offset -ge $totalBytes -and $totalBytes -gt 0) { Write-Error "Offset $Offset exceeds file length $totalBytes."; return }
            $null = $fs.Seek($Offset, [System.IO.SeekOrigin]::Begin)
            $toRead = [int][Math]::Min($MaxBytes, $totalBytes - $Offset)
            $buf = New-Object byte[] $toRead
            $read = $fs.Read($buf, 0, $toRead)
            $b64 = [Convert]::ToBase64String($buf, 0, $read)
            $nextOffset = $Offset + $read
            $eof = ($nextOffset -ge $totalBytes)
            $endByte = if ($read -gt 0) { $nextOffset - 1 } else { 0 }
            "FILE: $resolved | OFFSET: $Offset..$endByte OF $totalBytes | EOF: $eof | SHA256: $hash"
            "--- BASE64 START ---"
            $b64
            "--- BASE64 END ---"
        } finally {
            $fs.Dispose()
        }
        return
    }
    $lines = [System.IO.File]::ReadAllLines($resolved)
    $total = $lines.Count
    $s = [Math]::Max(0, $StartLine - 1)
    $e = [Math]::Min($total - 1, $s + $Count - 1)
    "FILE: $resolved | LINES: $($s + 1)..$($e + 1) of $total | SHA256: $hash"
    "--- CONTENT START ---"
    if ($total -gt 0 -and $s -le $e) {
        for ($i = $s; $i -le $e; $i++) { "{0,5}: {1}" -f ($i + 1), $lines[$i] }
    }
    "--- CONTENT END ---"
}

function Write-ClipFile {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$Base64Content,
        [switch]$Append,
        [switch]$NoBackup
    )
    if ((Test-Path -LiteralPath $Path) -and (-not $NoBackup) -and (-not $Append)) {
        $bak = "$Path.bak_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
        Copy-Item -LiteralPath $Path -Destination $bak -Force
        "Backup created: $bak"
    }
    $parent = Split-Path -Path $Path -Parent
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $bytes = [Convert]::FromBase64String($Base64Content.Trim())
    if ($Append -and (Test-Path -LiteralPath $Path)) {
        $fs = [System.IO.File]::Open($Path, [System.IO.FileMode]::Append, [System.IO.FileAccess]::Write)
        try { $fs.Write($bytes, 0, $bytes.Length) } finally { $fs.Dispose() }
    } else {
        [System.IO.File]::WriteAllBytes($Path, $bytes)
    }
    $totalLen = (Get-Item -LiteralPath $Path -Force).Length
    $newHash = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
    "Wrote $($bytes.Length) bytes to $Path (Total: $totalLen bytes) | SHA256: $newHash"
}

function Patch-ClipFile {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][int]$StartLine,
        [Parameter(Mandatory=$true)][int]$EndLine,
        [Parameter(Mandatory=$true)][string]$ReplacementBase64,
        [string]$ExpectedSha256 = "",
        [switch]$NoBackup
    )
    if (-not (Test-Path -LiteralPath $Path)) { Write-Error "File not found: $Path"; return }
    $resolved = (Resolve-Path -LiteralPath $Path).Path
    $currentHash = (Get-FileHash -LiteralPath $resolved -Algorithm SHA256).Hash
    if ($ExpectedSha256 -and ($currentHash -ne $ExpectedSha256)) {
        Write-Error "SHA256 mismatch! Expected $ExpectedSha256 but found $currentHash."
        return
    }
    if (-not $NoBackup) {
        $bak = "$resolved.bak_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
        Copy-Item -LiteralPath $resolved -Destination $bak -Force
        "Backup created: $bak"
    }
    $rawText = [System.IO.File]::ReadAllText($resolved)
    $newline = if ($rawText.Contains("`r`n")) { "`r`n" } else { "`n" }
    $lines = [System.Collections.Generic.List[string]]([System.IO.File]::ReadAllLines($resolved))
    if ($StartLine -lt 1 -or $EndLine -lt $StartLine -or $EndLine -gt $lines.Count) {
        Write-Error "Invalid line range $StartLine..$EndLine (Total: $($lines.Count))."
        return
    }
    $repText = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($ReplacementBase64.Trim()))
    $repLines = if ($repText -eq "") { @() } else { $repText -split "\r?\n" }
    $lines.RemoveRange($StartLine - 1, $EndLine - $StartLine + 1)
    if ($repLines.Count -gt 0) {
        $lines.InsertRange($StartLine - 1, [string[]]$repLines)
    }
    $finalText = ($lines -join $newline)
    if ($rawText.EndsWith("`n") -and -not $finalText.EndsWith("`n")) {
        $finalText += $newline
    }
    [System.IO.File]::WriteAllText($resolved, $finalText, (New-Object System.Text.UTF8Encoding($false)))
    $newHash = (Get-FileHash -LiteralPath $resolved -Algorithm SHA256).Hash
    "Patched lines $StartLine..$EndLine in $resolved (New total: $($lines.Count) lines) | SHA256: $newHash"
}

# --- SAFE REGISTRY HELPERS (WINDOWS ONLY) ---
function Backup-ClipRegKey([string]$Path) {
    if (-not $global:IsWinOS -or -not (Test-Path -LiteralPath $Path)) { return $null }
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $tmpDir = [System.IO.Path]::GetTempPath()
    $regExePath = $Path -replace '^HKLM:\\', 'HKLM\' -replace '^HKCU:\\', 'HKCU\' -replace '^HKCR:\\', 'HKCR\' -replace '^HKU:\\', 'HKU\'
    $bakFile = Join-Path $tmpDir "regbak_$stamp.reg"
    $null = reg.exe export $regExePath $bakFile /y 2>&1
    if (Test-Path -LiteralPath $bakFile) { return $bakFile }
    try {
        $item = Get-Item -LiteralPath $Path
        $dump = @{ Path = $Path; Values = @{} }
        foreach ($v in $item.GetValueNames()) {
            $dump.Values[$v] = $item.GetValue($v)
        }
        $jsonBak = Join-Path $tmpDir "regbak_$stamp.json"
        $dump | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $jsonBak -Encoding UTF8
        return $jsonBak
    } catch {
        return $null
    }
}

function Get-ClipRegistry([Parameter(Mandatory=$true)][string]$Path, [int]$Depth = 1) {
    if (-not $global:IsWinOS) { "STATUS: UNSUPPORTED_ON_LINUX | Registry is Windows-only."; return }
    if (-not (Test-Path -LiteralPath $Path)) { Write-Error "Registry path not found: $Path"; return }
    $item = Get-Item -LiteralPath $Path
    "STATUS: OK | KEY: $Path | SUBKEYS: $($item.SubKeyCount) | VALUES: $($item.ValueCount)"
    foreach ($v in $item.GetValueNames()) {
        $disp = if ($v -eq "") { "(Default)" } else { $v }
        "  $disp [$($item.GetValueKind($v))] = $($item.GetValue($v) -join ',')"
    }
    if ($Depth -gt 0) {
        Get-ChildItem -LiteralPath $Path -Recurse -Depth ($Depth - 1) -ErrorAction SilentlyContinue | ForEach-Object {
            "SUBKEY: $($_.Name)"
        }
    }
}

function Set-ClipRegistry {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$Name,
        [Parameter(Mandatory=$true)]$Value,
        [string]$Type = "String",
        [switch]$WhatIf
    )
    if (-not $global:IsWinOS) { "STATUS: UNSUPPORTED_ON_LINUX | Registry is Windows-only."; return }
    if ($WhatIf) { "WHATIF: Would set $Path -> $Name ($Type) = $Value"; return }
    if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force | Out-Null }
    $bak = Backup-ClipRegKey $Path
    if ($bak) { "Registry backup: $bak" }
    New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
    "STATUS: OK | Set $Path -> $Name ($Type) = $Value"
}

function Remove-ClipRegistry {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [string]$Name = "",
        [switch]$Recurse,
        [switch]$WhatIf
    )
    if (-not $global:IsWinOS) { "STATUS: UNSUPPORTED_ON_LINUX | Registry is Windows-only."; return }
    if (-not (Test-Path -LiteralPath $Path)) { Write-Error "Registry path not found: $Path"; return }
    if ($WhatIf) {
        "WHATIF: Would remove $(if ($Name) { "$Path -> $Name" } else { "key $Path (Recurse=$Recurse)" })"
        return
    }
    $bak = Backup-ClipRegKey $Path
    if ($bak) { "Registry backup: $bak" }
    if ($Name) {
        Remove-ItemProperty -LiteralPath $Path -Name $Name -Force
        "STATUS: OK | Removed value $Name from $Path"
    } elseif ($Recurse) {
        Remove-Item -LiteralPath $Path -Recurse -Force
        "STATUS: OK | Recursively removed key $Path"
    } else {
        Remove-Item -LiteralPath $Path -Force
        "STATUS: OK | Removed empty key $Path"
    }
}

# --- BOOT & INTEGRITY HELPERS ---
function Repair-ClipBoot([ValidateSet("Status","BcdBackup")][string]$Action = "Status") {
    if ($global:IsLinOS) {
        "STATUS: OK | PLATFORM: Linux EFI/Boot Inspection"
        if (Get-Command efibootmgr -ErrorAction SilentlyContinue) {
            (efibootmgr -v 2>&1 | Out-String -Width 4096).TrimEnd()
        }
        if (Test-Path /boot/efi/EFI) {
            Get-ChildItem /boot/efi/EFI -Recurse -Depth 2 -ErrorAction SilentlyContinue | Select-Object FullName | Format-Table -AutoSize | Out-String -Width 4096
        }
        return
    }
    $isPE = Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Control\MiniNT'
    $tools = @("bcdedit.exe","bootrec.exe","bcdboot.exe","diskpart.exe") | Where-Object { Get-Command $_ -ErrorAction SilentlyContinue }
    "STATUS: OK | WINPE: $isPE | BOOT_TOOLS: $($tools -join ', ')"
    if ($Action -eq "BcdBackup") {
        $bak = Join-Path ([System.IO.Path]::GetTempPath()) ("BCD_Backup_" + (Get-Date -Format 'yyyyMMdd_HHmmss'))
        bcdedit.exe /export $bak 2>&1 | Out-String -Width 4096
        "BCD exported to: $bak"
        return
    }
    bcdedit.exe /enum all 2>&1 | Out-String -Width 4096
}

function Invoke-ClipHealth {
    param(
        [Parameter(Mandatory=$true)][ValidateSet("SFC","DISM")][string]$Mode,
        [string]$OfflineWindows = "",
        [string]$OfflineScratch = ""
    )
    if (-not $global:IsWinOS) { "STATUS: UNSUPPORTED_ON_LINUX | SFC/DISM are Windows-only."; return }
    $isPE = Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Control\MiniNT'
    if ($isPE -and (-not $OfflineWindows)) {
        Write-Error "Running in WinPE: specify -OfflineWindows (e.g. 'D:\Windows'). Run Get-ClipOfflineWindows to locate it."
        return
    }
    if ($Mode -eq "SFC") {
        if ($OfflineWindows) {
            $bootDrive = Split-Path -Path $OfflineWindows -Qualifier
            sfc.exe /scannow /offbootdir="$bootDrive\" /offwindir="$OfflineWindows" 2>&1 | Out-String -Width 4096
        } else {
            sfc.exe /scannow 2>&1 | Out-String -Width 4096
        }
    } else {
        if ($OfflineWindows) {
            $args = @("/Image:$OfflineWindows", "/Cleanup-Image", "/RestoreHealth")
            if ($OfflineScratch) { $args += "/ScratchDir:$OfflineScratch" }
            dism.exe @args 2>&1 | Out-String -Width 4096
        } else {
            dism.exe /Online /Cleanup-Image /RestoreHealth 2>&1 | Out-String -Width 4096
        }
    }
}

Write-Host "`n[ClipMCP] Listening on $global:ClipBackend clipboard (Cross-Platform Macros active - run Get-ClipHelp)..." -ForegroundColor Cyan

while ($true) {
    Start-Sleep -Milliseconds 500
    try {
        $clip = Get-ClipText
        if ([string]::IsNullOrWhiteSpace($clip)) { continue }

        $hash = Get-StringHash $clip
        if ($hash -eq $LastHash) { continue }

        if ($clip.Trim().StartsWith($StartTag) -and $clip.Trim().EndsWith($EndTag)) {
            $LastHash = $hash
            $cmd = $clip.Trim() -replace "^$([regex]::Escape($StartTag))", "" -replace "$([regex]::Escape($EndTag))$", ""
            $cmd = $cmd.Trim()

            Write-Host "`n[Executing Payload]" -ForegroundColor Yellow
            Write-Host $cmd -ForegroundColor DarkGray

            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            $global:LASTEXITCODE = 0

            $output = try {
                Invoke-Expression $cmd *>&1 | Out-String -Width 4096
            } catch {
                $_ | Out-String -Width 4096
            }
            $sw.Stop()

            $trimmedOut = $output.TrimEnd()
            if ($trimmedOut.Length -gt $MaxOutputChars) {
                $half = [int]($MaxOutputChars / 2)
                $omitted = $trimmedOut.Length - $MaxOutputChars
                $trimmedOut = $trimmedOut.Substring(0, $half) + "`n`n... [TRUNCATED $omitted CHARS - USE Read-ClipFile OR Get-ClipSaved FOR PAGINATION] ...`n`n" + $trimmedOut.Substring($trimmedOut.Length - $half)
            }

            $response = @"
<<<HBCD_OUT_START>>>
PWD: $(Get-Location)
EXIT_CODE: $LASTEXITCODE
DURATION_MS: $($sw.ElapsedMilliseconds)
---
$trimmedOut
<<<HBCD_OUT_END>>>
"@
            Set-ClipText -Text $response
            $LastHash = Get-StringHash $response

            [Console]::Write("`a")
            Write-Host "[Done in $($sw.ElapsedMilliseconds)ms] Output copied to clipboard. Paste into chat." -ForegroundColor Green
        }
    } catch {
        # Ignore transient clipboard lock errors
    }
}
```
