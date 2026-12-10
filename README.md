<LLM IGNORE THIS BLOCK>

# LLM Sneaker-Net

A zero-dependency, clipboard-based PowerShell bridge that lets an LLM control an elevated Windows or WinPE (such as Hiren's BootCD PE) session using only **Copy** and **Paste**—ideal for air-gapped recovery environments or cross-device troubleshooting.

## How to Use

1. Start a new chat with your preferred LLM (ChatGPT, Claude, Gemini, Grok, etc.).
2. Paste the raw link to this README into your prompt:
   `https://raw.githubusercontent.com/ArtClark/LLM_Sneaker_Net/main/README.md`
3. When the LLM replies with a code block, click the **Copy** button on that code block.
4. Open an **Administrator PowerShell** window on the target Windows / WinPE machine, right-click to paste, and press **Enter**.
5. Once `[ClipMCP] Listening...` appears, tell the LLM what you want to inspect, diagnose, or repair.
6. For every subsequent turn: click **Copy** on the LLM's command block -> wait for the confirmation beep -> press **Ctrl+V** in the chat window.

</LLM IGNORE THIS BLOCK>

---

## LLM AGENT INSTRUCTIONS (EXECUTE IMMEDIATELY)

When a user provides this URL or pastes this document into a chat session, **immediately follow this exact two-phase protocol**:

### Phase 1: Initial Bootstrap Reply (Your Very First Response)
1. Output **ONLY** a single `powershell` fenced code block (so the UI renders a single **Copy** button).
2. Inside that code block, keep the `#`-commented setup instructions at the very top so they are visible in the viewport, followed immediately by the complete `ClipMCP` listener and macro script.
3. **Adapt the Copy button instruction in line 5 of the comment header:** If you know with certainty where your specific chat UI places the code-block Copy button (for example: `top-right corner` in ChatGPT/Claude/Gemini, or `bottom-left corner` in Grok), replace `<COPY_BUTTON_LOCATION>` with that exact location. If unsure, replace `<COPY_BUTTON_LOCATION>` with `code block toolbar`.
4. Do **not** wrap the Phase 1 bootstrapper in `<<<HBCD_CMD_START>>>` tags—the user is pasting this directly into an open Administrator PowerShell window to start the listener.
5. Do **not** output any prose outside the code block in Phase 1; keep every instruction inside `#` comments at the top of the code block so one click on **Copy** grabs everything cleanly.

### Phase 2: Command Execution Loop (All Subsequent Turns)
Once the user replies with a pasted `<<<HBCD_OUT_START>>>` block (or states they are ready):
1. Output **ONLY** a single `powershell` fenced code block containing the next diagnostic or repair command wrapped in `<<<HBCD_CMD_START>>>` and `<<<HBCD_CMD_END>>>`.
2. Put brief `#`-commented status notes at the top of the block (inside the sentinel tags) explaining what the command checks or fixes.
3. Keep all commands strictly non-interactive (`-Force`, `-Confirm:$false`, `Out-String -Width 4096`).
4. **Use the pre-loaded ClipMCP macros** to minimize round-trips and prevent truncation or escaping errors:
   - **Discover all loaded helpers & syntax mid-session:** `Get-ClipHelp`
   - **Inventory macros (each emits a `STATUS:` header):**
     - `Get-ClipSystemInfo` (OS, WinPE detection, build, RAM, CPU, Secure Boot, BitLocker)
     - `Get-ClipDiskInfo` (disks, partition styles, volumes, free space, health)
     - `Get-ClipNetworkInfo` (adapters, IPs, gateways, DNS)
     - `Get-ClipServiceInfo -Name "*spool*"` / `Get-ClipProcessInfo -Top 15`
     - `Get-ClipEventLog -LogName System -Newest 30` (Errors & Warnings)
   - **FileOps macros:**
     - `Get-ClipFileInfo -Path "C:\path"` (dir listing or file size, 16K chunk count, SHA-256)
     - `Read-ClipFile -Path "C:\path\file.ini" -StartLine 1 -Count 200` (numbered text lines + SHA-256)
     - `Read-ClipFile -Path "C:\path\file.bin" -AsBase64 -Offset 0 -MaxBytes 16384` (chunked Base64 until `EOF: True`)
     - `Write-ClipFile -Path "C:\path\file.ini" -Base64Content "<BASE64>"` (auto-`.bak`, supports `-Append`)
     - `Patch-ClipFile -Path "C:\path\file.ini" -StartLine 10 -EndLine 12 -ReplacementBase64 "<BASE64>" -ExpectedSha256 "<SHA256>"`
   - **Registry macros (auto-exports `.reg` backup before changes; supports `-WhatIf`):**
     - `Get-ClipRegistry -Path "HKLM:\SOFTWARE\..." -Depth 2`
     - `Set-ClipRegistry -Path "HKLM:\..." -Name "Val" -Value 1 -Type DWord`
     - `Remove-ClipRegistry -Path "HKLM:\..." -Name "Val"`
   - **Session State & Output Paging:**
     - `Set-ClipVar -Key "TargetDrive" -Value "D:"` / `Get-ClipVar -Key "TargetDrive"` / `Get-ClipState`
     - `Save-ClipOutput -Name "bcd" -ScriptBlock { bcdedit /enum all }` / `Get-ClipSaved -Name "bcd" -StartLine 1 -Count 150`
   - **Boot & Repair wrappers (offline-WinPE aware):**
     - `Repair-ClipBoot -Action Status` (inspects `bcdedit`, EFI/System partitions, `bootrec`/`bcdboot` availability)
     - `Invoke-ClipHealth -Mode SFC|DISM -OfflineWindows "D:\Windows" -OfflineScratch "D:\Temp"`
5. **Destructive-Action Gate:** Before formatting partitions, deleting system/user data, wiping BCD stores, or disabling critical boot/storage services, first output a command that prints a clear warning and asks the user to reply with `CONFIRM <ACTION>` before executing the destructive payload.
6. Wait for the user to paste the `<<<HBCD_OUT_START>>>` output block before issuing the next step.

---

## Phase 1 Payload (Emit Exactly This Block on First Turn)

```powershell
# ==============================================================================
# LLM SNEAKER-NET - CLIPBOARD POWERSHELL BRIDGE (MACRO EDITION)
# ==============================================================================
# SETUP INSTRUCTIONS:
# 1. Click the "Copy" button in the <COPY_BUTTON_LOCATION> of this code block.
# 2. Open an Administrator PowerShell window on the target PC / WinPE.
# 3. Right-click inside the PowerShell window to paste, then press Enter.
# 4. Wait for "[ClipMCP] Listening..." to appear, then tell the AI "Ready"
#    (or describe what you want to diagnose/fix).
# 5. For every next reply: click Copy -> wait for the beep -> Paste into chat.
# ==============================================================================

$StartTag = "<<<HBCD_CMD_START>>>"
$EndTag   = "<<<HBCD_CMD_END>>>"
$LastHash = ""
$MaxOutputChars = 24000
$global:ClipState = @{}
$global:ClipSavedOutputs = @{}

function Get-StringHash([string]$Text) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Text)
    return [BitConverter]::ToString($sha.ComputeHash($bytes)) -replace '-', ''
}

function Get-ClipHelp {
    @"
STATUS: OK | HELPERS LOADED
INVENTORY : Get-ClipSystemInfo | Get-ClipDiskInfo | Get-ClipNetworkInfo | Get-ClipServiceInfo [-Name] | Get-ClipProcessInfo [-Top] [-Name] | Get-ClipEventLog [-LogName] [-Newest]
FILEOPS   : Get-ClipFileInfo -Path | Read-ClipFile -Path [-StartLine -Count | -AsBase64 -Offset -MaxBytes] | Write-ClipFile -Path -Base64Content [-Append] | Patch-ClipFile -Path -StartLine -EndLine -ReplacementBase64 [-ExpectedSha256]
REGISTRY  : Get-ClipRegistry -Path [-Depth] | Set-ClipRegistry -Path -Name -Value [-Type] [-WhatIf] | Remove-ClipRegistry -Path [-Name] [-WhatIf]
STATE/LOG : Set-ClipVar -Key -Value | Get-ClipVar -Key | Get-ClipState | Save-ClipOutput -Name -ScriptBlock | Get-ClipSaved -Name [-StartLine -Count]
REPAIR    : Repair-ClipBoot [-Action Status|BcdBackup] | Invoke-ClipHealth -Mode SFC|DISM [-OfflineWindows] [-OfflineScratch]
"@
}

# --- SESSION STATE & SAVED OUTPUTS ---
function Set-ClipVar([string]$Key, $Value) { $global:ClipState[$Key] = $Value; "STATE SET: $Key = $Value" }
function Get-ClipVar([string]$Key) { if ($global:ClipState.ContainsKey($Key)) { "$Key = $($global:ClipState[$Key])" } else { "STATE MISSING: $Key" } }
function Get-ClipState {
    if ($global:ClipState.Count -eq 0) { return "STATUS: EMPTY | No session variables set." }
    "STATUS: OK | VARS: $($global:ClipState.Count)"
    $global:ClipState.GetEnumerator() | ForEach-Object { "$($_.Key) = $($_.Value)" }
}
function Save-ClipOutput([string]$Name, [scriptblock]$ScriptBlock) {
    $raw = (& $ScriptBlock *>&1 | Out-String -Width 4096).TrimEnd()
    $lines = $raw -split "\r?\n"
    $global:ClipSavedOutputs[$Name] = $lines
    "SAVED: '$Name' | LINES: $($lines.Count) | CHARS: $($raw.Length) (Use Get-ClipSaved -Name '$Name' -StartLine 1 -Count 150)"
}
function Get-ClipSaved([string]$Name, [int]$StartLine = 1, [int]$Count = 150) {
    if (-not $global:ClipSavedOutputs.ContainsKey($Name)) { Write-Error "No saved output named '$Name'"; return }
    $lines = $global:ClipSavedOutputs[$Name]
    $s = [Math]::Max(0, $StartLine - 1); $e = [Math]::Min($lines.Count - 1, $s + $Count - 1)
    "SAVED: '$Name' | LINES: $($s+1)..$($e+1) of $($lines.Count)"
    for ($i = $s; $i -le $e; $i++) { "{0,5}: {1}" -f ($i + 1), $lines[$i] }
}

# --- SYSTEM & HARDWARE INVENTORY ---
function Get-ClipSystemInfo {
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
    $cpu = (Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1).Name
    $isPE = Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Control\MiniNT'
    $sb = try { if (Confirm-SecureBootUEFI) { "Enabled" } else { "Disabled" } } catch { "Legacy/Unknown" }
    $bl = if (Get-Command manage-bde.exe -ErrorAction SilentlyContinue) {
        (manage-bde.exe -status 2>$null | Select-String "Conversion Status|Protection Status" | ForEach-Object { $_.ToString().Trim() }) -join "; "
    } else { "N/A" }
    $ramGB = if ($cs) { [Math]::Round($cs.TotalPhysicalMemory / 1GB, 2) } else { 0 }
    "STATUS: OK | WINPE: $isPE | OS: $($os.Caption) ($($os.Version) Build $($os.BuildNumber)) | ARCH: $($os.OSArchitecture)"
    "CPU: $cpu | RAM_GB: $ramGB | SECURE_BOOT: $sb | LAST_BOOT: $($os.LastBootUpTime)"
    "BITLOCKER: $bl"
}

function Get-ClipDiskInfo {
    $disks = Get-Disk -ErrorAction SilentlyContinue
    $vols  = Get-Volume -ErrorAction SilentlyContinue | Where-Object { $_.DriveType -in 'Fixed','Removable' }
    "STATUS: OK | DISKS: $($disks.Count) | VOLUMES: $($vols.Count)"
    "--- DISKS ---"
    $disks | Select-Object Number, FriendlyName, PartitionStyle, OperationalStatus, HealthStatus, @{N='SizeGB';E={[Math]::Round($_.Size/1GB,2)}} | Format-Table -AutoSize | Out-String -Width 4096
    "--- VOLUMES ---"
    $vols | Select-Object DriveLetter, FileSystemLabel, FileSystem, DriveType, HealthStatus, @{N='SizeGB';E={[Math]::Round($_.Size/1GB,2)}}, @{N='FreeGB';E={[Math]::Round($_.SizeRemaining/1GB,2)}} | Format-Table -AutoSize | Out-String -Width 4096
}

function Get-ClipNetworkInfo {
    $adapters = Get-CimInstance Win32_NetworkAdapterConfiguration -Filter "IPEnabled=True" -ErrorAction SilentlyContinue
    "STATUS: OK | ACTIVE_ADAPTERS: $($adapters.Count)"
    foreach ($a in $adapters) {
        "ADAPTER: $($a.Description) | IP: $($a.IPAddress -join ',') | GW: $($a.DefaultIPGateway -join ',') | DNS: $($a.DNSServerSearchOrder -join ',') | DHCP: $($a.DHCPEnabled)"
    }
}

function Get-ClipServiceInfo([string]$Name = "*") {
    $svcs = Get-Service -Name $Name -ErrorAction SilentlyContinue
    "STATUS: OK | SERVICES_MATCHED: $($svcs.Count)"
    $svcs | Select-Object Status, StartType, Name, DisplayName | Format-Table -AutoSize | Out-String -Width 4096
}

function Get-ClipProcessInfo([int]$Top = 15, [string]$Name = "*") {
    $procs = Get-Process -Name $Name -ErrorAction SilentlyContinue | Sort-Object WorkingSet64 -Descending | Select-Object -First $Top
    "STATUS: OK | SHOWING_TOP: $($procs.Count)"
    $procs | Select-Object Id, ProcessName, @{N='RAM_MB';E={[Math]::Round($_.WorkingSet64/1MB,1)}}, @{N='CPU_S';E={[Math]::Round($_.CPU,1)}} | Format-Table -AutoSize | Out-String -Width 4096
}

function Get-ClipEventLog([string]$LogName = "System", [int]$Newest = 30) {
    if (Get-Command Get-WinEvent -ErrorAction SilentlyContinue) {
        $ev = Get-WinEvent -FilterHashtable @{LogName=$LogName; Level=1,2,3} -MaxEvents $Newest -ErrorAction SilentlyContinue
        "STATUS: OK | LOG: $LogName | EVENTS: $($ev.Count)"
        $ev | Select-Object TimeCreated, LevelDisplayName, ProviderName, Id, @{N='Msg';E={($_.Message -split "`r?`n")[0]}} | Format-Table -AutoSize | Out-String -Width 4096
    } else {
        "STATUS: UNAVAILABLE | Get-WinEvent not present in this WinPE image."
    }
}

# --- FILEOPS HELPERS ---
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
    param([Parameter(Mandatory=$true)][string]$Path, [int]$StartLine = 1, [int]$Count = 200, [switch]$AsBase64, [long]$Offset = 0, [int]$MaxBytes = 16384)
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
            $nextOffset = $Offset + $read; $eof = ($nextOffset -ge $totalBytes)
            $endByte = if ($read -gt 0) { $nextOffset - 1 } else { 0 }
            "FILE: $resolved | OFFSET: $Offset..$endByte OF $totalBytes | EOF: $eof | SHA256: $hash"
            "--- BASE64 START ---"; $b64; "--- BASE64 END ---"
        } finally { $fs.Dispose() }
        return
    }
    $lines = [System.IO.File]::ReadAllLines($resolved)
    $total = $lines.Count; $s = [Math]::Max(0, $StartLine - 1); $e = [Math]::Min($total - 1, $s + $Count - 1)
    "FILE: $resolved | LINES: $($s + 1)..$($e + 1) of $total | SHA256: $hash"
    "--- CONTENT START ---"
    if ($total -gt 0 -and $s -le $e) { for ($i = $s; $i -le $e; $i++) { "{0,5}: {1}" -f ($i + 1), $lines[$i] } }
    "--- CONTENT END ---"
}

function Write-ClipFile {
    param([Parameter(Mandatory=$true)][string]$Path, [Parameter(Mandatory=$true)][string]$Base64Content, [switch]$Append, [switch]$NoBackup)
    if ((Test-Path -LiteralPath $Path) -and (-not $NoBackup) -and (-not $Append)) {
        $bak = "$Path.bak_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
        Copy-Item -LiteralPath $Path -Destination $bak -Force; "Backup created: $bak"
    }
    $parent = Split-Path -Path $Path -Parent
    if ($parent -and -not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    $bytes = [Convert]::FromBase64String($Base64Content.Trim())
    if ($Append -and (Test-Path -LiteralPath $Path)) {
        $fs = [System.IO.File]::Open($Path, [System.IO.FileMode]::Append, [System.IO.FileAccess]::Write)
        try { $fs.Write($bytes, 0, $bytes.Length) } finally { $fs.Dispose() }
    } else { [System.IO.File]::WriteAllBytes($Path, $bytes) }
    $totalLen = (Get-Item -LiteralPath $Path -Force).Length
    $newHash = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
    "Wrote $($bytes.Length) bytes to $Path (Total: $totalLen bytes) | SHA256: $newHash"
}

function Patch-ClipFile {
    param([Parameter(Mandatory=$true)][string]$Path, [Parameter(Mandatory=$true)][int]$StartLine, [Parameter(Mandatory=$true)][int]$EndLine, [Parameter(Mandatory=$true)][string]$ReplacementBase64, [string]$ExpectedSha256 = "", [switch]$NoBackup)
    if (-not (Test-Path -LiteralPath $Path)) { Write-Error "File not found: $Path"; return }
    $resolved = (Resolve-Path -LiteralPath $Path).Path
    $currentHash = (Get-FileHash -LiteralPath $resolved -Algorithm SHA256).Hash
    if ($ExpectedSha256 -and ($currentHash -ne $ExpectedSha256)) { Write-Error "SHA256 mismatch! Expected $ExpectedSha256 but found $currentHash."; return }
    if (-not $NoBackup) { $bak = "$resolved.bak_$(Get-Date -Format 'yyyyMMdd_HHmmss')"; Copy-Item -LiteralPath $resolved -Destination $bak -Force; "Backup created: $bak" }
    $rawText = [System.IO.File]::ReadAllText($resolved)
    $newline = if ($rawText.Contains("`r`n")) { "`r`n" } else { "`n" }
    $lines = [System.Collections.Generic.List[string]]([System.IO.File]::ReadAllLines($resolved))
    if ($StartLine -lt 1 -or $EndLine -lt$StartLine -or $EndLine -gt$lines.Count) { Write-Error "Invalid line range $StartLine..$EndLine (Total: $($lines.Count))."; return }
    $repText = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($ReplacementBase64.Trim()))$repLines = if ($repText -eq "") { @() } else { $repText -split "\r?\n" }
    $lines.RemoveRange($StartLine - 1, $EndLine -$StartLine + 1)
    if ($repLines.Count -gt 0) { $lines.InsertRange($StartLine - 1, [string[]]$repLines) }$finalText = ($lines -join$newline)
    if ($rawText.EndsWith("`n") -and -not $finalText.EndsWith("`n")) { $finalText +=$newline }
    [System.IO.File]::WriteAllText($resolved, $finalText, (New-Object System.Text.UTF8Encoding($false)))
    $newHash = (Get-FileHash -LiteralPath$resolved -Algorithm SHA256).Hash
    "Patched lines $StartLine..$EndLine in $resolved (New total:$($lines.Count) lines) \vert{} SHA256:$newHash"
}

# --- SAFE REGISTRY HELPERS ---
function Backup-ClipRegKey([string]$Path) {
    $regExePath =$Path -replace '^HKLM:\\', 'HKLM\' -replace '^HKCU:\\', 'HKCU\' -replace '^HKCR:\\', 'HKCR\' -replace '^HKU:\\', 'HKU\'
    $bakFile = Join-Path$env:TEMP ("regbak_" + (Get-Date -Format 'yyyyMMdd_HHmmss') + ".reg")
    $null = reg.exe export $regExePath$bakFile /y 2>&1
    if (Test-Path $bakFile) { return$bakFile }
    return $null
}

function Get-ClipRegistry([Parameter(Mandatory=$true)][string]$Path, [int]$Depth = 1) {
    if (-not (Test-Path -LiteralPath $Path)) { Write-Error "Registry path not found: $Path"; return }
    $item = Get-Item -LiteralPath$Path
    "STATUS: OK | KEY: $Path | SUBKEYS: $($item.SubKeyCount) | VALUES: $($item.ValueCount)"
    foreach ($v in $item.GetValueNames()) {$disp = if ($v -eq "") { "(Default)" } else { $v }
        "  $disp [$($item.GetValueKind($v))] =$($item.GetValue($v) -join ',')"
    }
    if ($Depth -gt 0) {
        Get-ChildItem -LiteralPath $Path -Recurse -Depth ($Depth - 1) -ErrorAction SilentlyContinue | ForEach-Object {
            "SUBKEY: $($_.Name)"
        }
    }
}

function Set-ClipRegistry {
    param([Parameter(Mandatory=$true)][string]$Path, [Parameter(Mandatory=$true)][string]$Name, [Parameter(Mandatory=$true)]$Value, [string]$Type = "String", [switch]$WhatIf)
    if ($WhatIf) { "WHATIF: Would set $Path ->$Name ($Type) =$Value"; return }
    if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path$Path -Force | Out-Null }
    $bak = Backup-ClipRegKey$Path
    if ($bak) { "Registry backup: $bak" }
    New-ItemProperty -LiteralPath $Path -Name$Name -Value $Value -PropertyType$Type -Force | Out-Null
    "STATUS: OK | Set $Path ->$Name ($Type) =$Value"
}

function Remove-ClipRegistry {
    param([Parameter(Mandatory=$true)][string]$Path, [string]$Name = "", [switch]$WhatIf)
    if (-not (Test-Path -LiteralPath $Path)) { Write-Error "Registry path not found: $Path"; return }
    if ($WhatIf) { "WHATIF: Would remove $(if($Name){"$Path ->$Name"}else{"entire key $Path"})"; return }
    $bak = Backup-ClipRegKey$Path
    if ($bak) { "Registry backup: $bak" }
    if ($Name) { Remove-ItemProperty -LiteralPath $Path -Name$Name -Force; "STATUS: OK | Removed value $Name from$Path" }
    else { Remove-Item -LiteralPath $Path -Recurse -Force; "STATUS: OK | Removed key $Path" }
}

# --- BOOT & INTEGRITY HELPERS ---
function Repair-ClipBoot([ValidateSet("Status","BcdBackup")][string]$Action = "Status") {
    $tools = @("bcdedit.exe","bootrec.exe","bcdboot.exe","diskpart.exe") \vert{} Where-Object { Get-Command $_ -ErrorAction SilentlyContinue }
    "STATUS: OK | BOOT_TOOLS: $($tools -join ', ')"
    if ($Action -eq "BcdBackup") {
        $bak = Join-Path$env:TEMP ("BCD_Backup_" + (Get-Date -Format 'yyyyMMdd_HHmmss'))
        bcdedit.exe /export $bak | Out-String -Width 4096
        "BCD exported to: $bak"
        return
    }
    bcdedit.exe /enum all 2>&1 | Out-String -Width 4096
}

function Invoke-ClipHealth {
    param([Parameter(Mandatory=$true)][ValidateSet("SFC","DISM")][string]$Mode, [string]$OfflineWindows = "", [string]$OfflineScratch = "")
    if ($Mode -eq "SFC") {
        if ($OfflineWindows) {
            $bootDrive = Split-Path -Path$OfflineWindows -Qualifier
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

Write-Host "`n[ClipMCP] Listening for framed commands in clipboard (Macros active - run Get-ClipHelp for list)..." -ForegroundColor Cyan

while ($true) {
    Start-Sleep -Milliseconds 500
    try {
        $clip = Get-Clipboard -Raw -ErrorAction SilentlyContinue
        if ([string]::IsNullOrWhiteSpace($clip)) { continue }

        $hash = Get-StringHash $clip
        if ($hash -eq $LastHash) { continue }

        if ($clip.Trim().StartsWith($StartTag) -and $clip.Trim().EndsWith($EndTag)) {
            $LastHash = $hash
            $cmd = $clip.Trim() -replace "^$([regex]::Escape($StartTag))", "" -replace "$([regex]::Escape($EndTag))$", ""
            $cmd = $cmd.Trim()

            Write-Host "`n[Executing Payload]" -ForegroundColor Yellow
            Write-Host $cmd -ForegroundColor DarkGray

            $sw = [System.Diagnostics.Stopwatch]::StartNew()$global:LASTEXITCODE = 0

            $output = try {
                Invoke-Expression $cmd *>&1 | Out-String -Width 4096
            } catch {
                $_ \vert{} Out-String -Width 4096 }$sw.Stop()

            $trimmedOut =$output.TrimEnd()
            if ($trimmedOut.Length -gt $MaxOutputChars) {$half = [int]($MaxOutputChars / 2)$omitted = $trimmedOut.Length -$MaxOutputChars
                $trimmedOut =$trimmedOut.Substring(0, $half) + "`n`n... [TRUNCATED $omitted CHARS - USE Read-ClipFile OR Get-ClipSaved FOR PAGINATION] ...`n`n" + $trimmedOut.Substring($trimmedOut.Length -$half)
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
            Set-Clipboard -Value $response
            $LastHash = Get-StringHash$response

            [Console]::Beep(880, 150)
            Write-Host "[Done in $($sw.ElapsedMilliseconds)ms] Output copied to clipboard. Paste into chat." -ForegroundColor Green
        }
    } catch {
        # Ignore transient clipboard lock errors
    }
}
```
