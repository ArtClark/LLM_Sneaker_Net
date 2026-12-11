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
5. Once `[ClipMCP 0.2.0] Listening...` appears, tell the LLM what you want to inspect, diagnose, or repair.
6. For every subsequent turn: click **Copy** on the LLM's command block -> wait for the terminal bell -> paste into the chat window.

## Testing & Known Failure Modes

* [tests/SMOKE-TEST.md](tests/SMOKE-TEST.md) — the manual, evidence-collecting checklist for a real Windows/WinPE box: clipboard backend, console status, beeps, title, `STOP`, truncation, chatbox sizing, and the optional offline hive/BCD checks. This covers what the automated suite cannot prove.
* [KNOWN-LLM-CODING-WEAKNESSES.md](KNOWN-LLM-CODING-WEAKNESSES.md) — the concrete defect patterns this payload was hardened against, each tied to the black-box test that now guards it, plus the review questions those defects suggest.
* [tests/receipts/v0.2.0-test-runs.txt](tests/receipts/v0.2.0-test-runs.txt) — recorded suite results for v0.2.0.

Run the automated suite before trusting a change: `powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-tests.ps1`. The default run does not touch the real clipboard or run SFC/DISM/bcdedit; pass `-IncludeIntegration`, `-IncludeSlow`, or `-StrictSpec` for the broader checks.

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
2. **Always include a completeness header.** Immediately inside the start sentinel, put `LINES=<number of body lines>` followed by a line containing only `---`, then the command body. The listener counts the body, refuses a mismatch, and shows an `[Incomplete packet]` warning instead of half-running a truncated paste. `SHA256=<hex>` is optional and only proves the body was not corrupted.
   ```
   <<<HBCD_CMD_START>>>
   LINES=2
   ---
   # comments count as body lines too
   Get-ClipSystemInfo
   <<<HBCD_CMD_END>>>
   ```
3. Put brief `#`-commented status notes at the top of the body (inside the sentinel tags) explaining what the command checks or fixes.
4. Keep all commands strictly non-interactive (`-Force`, `-Confirm:$false`, `Out-String -Width 4096`).
5. **Adapt commands to the detected OS (`WINDOWS` vs `LINUX` reported by `Get-ClipSystemInfo`):**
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
     - `Get-ClipFileInfo -Path "/etc/fstab"` (dir listing or file size, 16K chunk count, encoding, SHA-256)
     - `Read-ClipFile -Path "/etc/fstab" -StartLine 1 -Count 200` (numbered text lines + SHA-256; detects UTF-8/UTF-16/ANSI and refuses to dump binary)
     - `Read-ClipFile -Path "/path/file.bin" -AsBase64 -Offset 0 -MaxBytes 16384` (chunked Base64 until `EOF: True`)
     - `Write-ClipFile -Path "/path/file.conf" -Base64Content "<BASE64>"` (auto-`.bak`, also on `-Append`)
     - `Patch-ClipFile -Path "/path/file.conf" -StartLine 10 -EndLine 12 -ReplacementBase64 "<BASE64>" -ExpectedSha256 "<SHA256>"` (preserves BOM, UTF-16, CRLF/LF, and the trailing newline)
   - **Windows-only Registry macros (auto-backup before changes; supports `-WhatIf`):**
     - `Get-ClipRegistry -Path "HKLM:\SOFTWARE\..." -Depth 2`
     - `Set-ClipRegistry -Path "HKLM:\..." -Name "Val" -Value 1 -Type DWord`
     - `Remove-ClipRegistry -Path "HKLM:\..." -Name "Val"`
     - `Mount-ClipHive -Path "D:\" [-Key "HKLM\SNEAKER_OFF"] [-WhatIf]` / `Dismount-ClipHive [-All] [-WhatIf]` (offline hives, elevation required)
   - **Session State & Output Paging:**
     - `Set-ClipVar -Key "TargetRoot" -Value "/mnt/win"` / `Get-ClipVar -Key "TargetRoot"` / `Get-ClipState` / `Clear-ClipState`
     - `Save-ClipOutput -Name "dmesg" -ScriptBlock { dmesg -T }` / `Get-ClipSaved -Name "dmesg" -StartLine 1 -Count 150` / `Clear-ClipSaved`
     - `Get-ClipTranscript -StartLine 1 -Count 150` (everything executed this session, on disk)
      - `Set-ClipChatboxMaxLength -Chars 8000` / `Get-ClipChatboxMaxLength` (declare the chat input ceiling; `0` clears it)
   - **Packet helpers and recovery:** `Test-ClipPacket -Text "<paste>"` (Complete / Incomplete / NotAPacket) / `Restore-ClipLast` / `Restore-ClipLast -Packet`
   - **Boot & Repair wrappers:**
     - `Repair-ClipBoot -Action Status [-Store "D:\EFI\Microsoft\Boot\BCD"]` (`bcdedit` on Windows/WinPE; `efibootmgr` + `/boot/efi` on Linux)
     - `Repair-ClipBoot -Action BcdBackup [-Store ...]` (exports the BCD to `%TEMP%`)
     - `Invoke-ClipHealth -Mode SFC|DISM -OfflineWindows "D:\Windows"` (Windows/WinPE only)
6. **Enforced Destructive-Action Gate:**
   - Before formatting/partitioning disks, wiping bootloaders/BCD stores, deleting system/user directories, or disabling critical services, first run `Request-ClipConfirm -ActionId "wipe_bcd" -Summary "Rebuild BCD store"` which outputs a `CONFIRM_TOKEN` and warning.
   - Only after the user explicitly confirms in chat may your next payload call `Assert-ClipConfirm -Token "<TOKEN>"` immediately before executing the destructive operation. A wrong token does not burn the staged action.
7. Wait for the user to paste the `<<<HBCD_OUT_START>>>` output block before issuing the next step.
8. **Live status and recovery:** the listener prints `[1/3] packet ...`, `[2/3] running ...`, `[3/3] ... chars ...` and mirrors the current phase in the terminal title. Beeps: one high = output copied; two low = errors (see `ERRORS:`); three short = incomplete packet (refused); two-tone = truncated. If the clipboard was overwritten before you copied it, run `Restore-ClipLast` (or `Restore-ClipLast -Packet`). The output header carries `VERSION`, `PACKET`, `LINES`, `ERRORS`, `EXIT_CODE` / `NATIVE_EXIT_CODE`, `DURATION_MS`, `TRUNCATED`, and `CHATBOX_MAX` / `OUTPUT_LIMIT` (`ERRORS` is the authoritative failure signal). If the human's chat UI truncates long pastes, have them run `Set-ClipChatboxMaxLength -Chars 8000` (`0` clears it); every response, header included, is then trimmed to fit and reports `TRUNCATED: True`. `CHATBOX_MAX: 0` means no ceiling was declared. When a response is truncated, page the data with `Read-ClipFile` / `Get-ClipSaved`; do not ask for the same full output again. To stop the listener, send a packet whose body is exactly `STOP`.

---

## Phase 1 Payload (Emit Exactly This Block on First Turn)

```powershell
# ==============================================================================
# LLM SNEAKER-NET v0.2.0 - CROSS-PLATFORM CLIPBOARD POWERSHELL BRIDGE
# ==============================================================================
# SETUP INSTRUCTIONS:
# 1. Click the "Copy" button in the <COPY_BUTTON_LOCATION> of this code block.
# 2. Open an elevated PowerShell window (Admin powershell.exe on Windows/WinPE,
#    or pwsh on Linux with wl-clipboard or xclip/xsel installed).
# 3. Paste into the PowerShell window and press Enter.
# 4. Wait for "[ClipMCP ...] Listening..." to appear, then tell the AI "Ready"
#    (or describe what you want to diagnose/fix).
# 5. For every next reply: click Copy -> wait for the bell -> Paste into chat.
# 6. If you copied something else and lost the output, run Restore-ClipLast.
# ==============================================================================

try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

$global:ClipVersion = "0.2.0"
$StartTag = "<<<HBCD_CMD_START>>>"
$EndTag   = "<<<HBCD_CMD_END>>>"
$LastHash = ""
$MaxOutputChars = 24000
$global:ClipState = @{}
$global:ClipSavedOutputs = @{}
$global:ClipPendingConfirm = $null
$global:ClipLastPacket = $null
$global:ClipLastResponse = $null
$global:ClipMountedHives = @{}
$global:ClipStatusQuiet = $false
$global:ClipVerbose = $false
# The model cannot see how much text the human's chat UI will accept. When a
# human declares it with Set-ClipChatboxMaxLength, every response is trimmed to
# fit (header included). 0 means "not declared".
$global:ClipChatboxMaxLength = 0
$global:ClipResponseReserve = 700
$global:ClipTranscriptDir = Join-Path ([System.IO.Path]::GetTempPath()) "sneakernet"
$global:ClipTranscriptPath = Join-Path $global:ClipTranscriptDir "transcript.log"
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

# --- CONSOLE STATUS, SIGNALS, PACKET PROTOCOL, RECOVERY ---
# Status goes to the host (PowerShell stream 6) only. Data goes to the
# clipboard. Never mix the two: the listener captures every stream of the
# payload, so a status line written inside that capture would end up in the
# LLM's packet.
function Write-ClipStatus {
    param(
        [Parameter(Mandatory=$true)][string]$Message,
        [ValidateSet('Info','Run','Ok','Warn','Fail')][string]$Level = 'Info',
        [switch]$NoTitle,
        [switch]$Quiet
    )
    if (-not $Quiet -and -not $global:ClipStatusQuiet) {
        $color = switch ($Level) {
            'Run'  { 'Yellow' }
            'Ok'   { 'Green' }
            'Warn' { 'DarkYellow' }
            'Fail' { 'Red' }
            default { 'Cyan' }
        }
        Write-Host $Message -ForegroundColor $color
    }
    if (-not $NoTitle) {
        try {
            $title = "ClipMCP $($global:ClipVersion) | $Message"
            if ($title.Length -gt 120) { $title = $title.Substring(0, 117) + '...' }
            [Console]::Title = $title
        } catch {}
    }
}

function Invoke-ClipSignal {
    param([ValidateSet('Done','Fail','Incomplete','Truncated')][string]$Kind = 'Done')
    try {
        switch ($Kind) {
            'Done'       { [Console]::Beep(1200, 120) }
            'Fail'       { [Console]::Beep(420, 160); Start-Sleep -Milliseconds 90; [Console]::Beep(420, 160) }
            'Incomplete' { 1..3 | ForEach-Object { [Console]::Beep(900, 90); Start-Sleep -Milliseconds 80 } }
            'Truncated'  { [Console]::Beep(1000, 70); Start-Sleep -Milliseconds 60; [Console]::Beep(700, 110) }
        }
    } catch {}
}

function Save-ClipTranscript {
    param(
        [string]$PacketHash = '',
        [string]$Command = '',
        [string]$Output = '',
        [int]$DurationMs = 0,
        [bool]$HadErrors = $false
    )
    try {
        if (-not (Test-Path -LiteralPath $global:ClipTranscriptDir)) {
            New-Item -ItemType Directory -Path $global:ClipTranscriptDir -Force | Out-Null
        }
        if ((Test-Path -LiteralPath $global:ClipTranscriptPath) -and ((Get-Item -LiteralPath $global:ClipTranscriptPath).Length -gt 2097152)) {
            $rotated = "$($global:ClipTranscriptPath).1"
            Move-Item -LiteralPath $global:ClipTranscriptPath -Destination $rotated -Force
        }
        $entry = @(
            ("=== {0} | packet {1} | {2}ms | errors={3} ===" -f (Get-Date -Format 'o'), $PacketHash, $DurationMs, $HadErrors),
            "CMD: $Command",
            $Output,
            ''
        ) -join [Environment]::NewLine
        Add-Content -LiteralPath $global:ClipTranscriptPath -Value $entry -Encoding UTF8
        return $global:ClipTranscriptPath
    } catch {
        return $null
    }
}

function Get-ClipTranscript {
    param([int]$StartLine = 1, [int]$Count = 150)
    if (-not (Test-Path -LiteralPath $global:ClipTranscriptPath)) { return "STATUS: EMPTY | No transcript yet." }
    $lines = [System.IO.File]::ReadAllLines($global:ClipTranscriptPath)
    $total = $lines.Count
    if ($total -eq 0) { return "STATUS: EMPTY | Transcript is empty." }
    $s = [Math]::Min([Math]::Max(0, $StartLine - 1), $total - 1)
    $e = [Math]::Min($total - 1, $s + [Math]::Max(1, $Count) - 1)
    "TRANSCRIPT: $($global:ClipTranscriptPath) | LINES: $($s + 1)..$($e + 1) of $total"
    for ($i = $s; $i -le $e; $i++) { "{0,5}: {1}" -f ($i + 1), $lines[$i] }
}

function Format-ClipOutput {
    param(
        [AllowEmptyString()][string]$Text = '',
        [int]$Limit = $MaxOutputChars
    )
    $t = if ($null -eq $Text) { '' } else { $Text.TrimEnd() }
    $truncated = $false
    $omitted = 0
    if ($Limit -lt 1) { $Limit = 1 }
    if ($t.Length -gt $Limit) {
        $template = "`n`n... [TRUNCATED {0} CHARS - USE Read-ClipFile OR Get-ClipSaved FOR PAGINATION] ...`n`n"
        $omitted = $t.Length - $Limit
        for ($pass = 0; $pass -lt 8; $pass++) {
            $marker = $template -f $omitted
            $keep = $Limit - $marker.Length
            if ($keep -lt 0) { $keep = 0 }
            $newOmitted = [Math]::Max(0, $t.Length - $keep)
            if ($newOmitted -eq $omitted) { break }
            $omitted = $newOmitted
        }
        $marker = $template -f $omitted
        $keep = [Math]::Max(0, $Limit - $marker.Length)
        $head = [int][Math]::Ceiling($keep / 2)
        $tail = $keep - $head
        $t = $t.Substring(0, $head) + $marker + $(if ($tail -gt 0) { $t.Substring($t.Length - $tail) } else { '' })
        if ($t.Length -gt $Limit) { $t = $t.Substring(0, $Limit) }
        $truncated = $true
    }
    [pscustomobject]@{ Text = $t; Truncated = $truncated; Omitted = $omitted; Length = $t.Length }
}

# --- RESPONSE SIZING (CHATBOX LIMIT) ---
# A model cannot see the human's chat input limit, so a paste that fits the
# payload budget can still be cut by the UI before the model reads it. Declare
# the ceiling once; every response then advertises it and fits inside it.
function Get-ClipOutputLimit {
    $limit = $MaxOutputChars
    if ($global:ClipChatboxMaxLength -gt 0) {
        $fitted = $global:ClipChatboxMaxLength - $global:ClipResponseReserve
        if ($fitted -lt 1) { $fitted = 1 }
        if ($fitted -lt $limit) { $limit = $fitted }
    }
    return $limit
}

function Set-ClipChatboxMaxLength {
    param([Parameter(Mandatory=$true)][ValidateRange(0, 200000)][int]$Chars)
    $global:ClipChatboxMaxLength = $Chars
    if ($Chars -eq 0) {
        "CHATBOX: CLEARED | No declared limit. Responses use OUTPUT_LIMIT: $($MaxOutputChars)."
    } else {
        "CHATBOX: $Chars | OUTPUT_LIMIT: $(Get-ClipOutputLimit) | Responses, header included, will fit this many chars."
    }
}

function Get-ClipChatboxMaxLength {
    "CHATBOX_MAX: $($global:ClipChatboxMaxLength) | OUTPUT_LIMIT: $(Get-ClipOutputLimit)"
}

function New-ClipResponse {
    param(
        [Parameter(Mandatory=$true)][string]$PacketHash,
        [Parameter(Mandatory=$true)][int]$Lines,
        [AllowEmptyString()][string]$Output = '',
        [int]$ErrorCount = 0,
        [string]$NativeExit = '-',
        [long]$DurationMs = 0
    )
    $limit = Get-ClipOutputLimit
    $fmt = Format-ClipOutput -Text $Output -Limit $limit
    $render = {
        param([int]$BodyLimit, $Formatted)
        @"
<<<HBCD_OUT_START>>>
VERSION: $($global:ClipVersion)
PWD: $(Get-Location)
PACKET: $PacketHash | LINES: $Lines
CHATBOX_MAX: $($global:ClipChatboxMaxLength) | OUTPUT_LIMIT: $BodyLimit
ERRORS: $ErrorCount
EXIT_CODE: $NativeExit
NATIVE_EXIT_CODE: $NativeExit
DURATION_MS: $DurationMs
TRUNCATED: $($Formatted.Truncated)
---
$($Formatted.Text)
<<<HBCD_OUT_END>>>
"@
    }
    $text = & $render -BodyLimit $limit -Formatted $fmt
    # The reserve is conservative, but a long PWD can still push the envelope
    # over. Shrink the body until the real packet fits the declared ceiling.
    if ($global:ClipChatboxMaxLength -gt 0) {
        for ($pass = 0; $pass -lt 4 -and $text.Length -gt $global:ClipChatboxMaxLength -and $limit -gt 1; $pass++) {
            $limit = [Math]::Max(1, $limit - ($text.Length - $global:ClipChatboxMaxLength))
            $fmt = Format-ClipOutput -Text $Output -Limit $limit
            $text = & $render -BodyLimit $limit -Formatted $fmt
        }
    }
    [pscustomobject]@{ Text = $text; Body = $fmt.Text; Truncated = $fmt.Truncated; Limit = $limit; Length = $text.Length }
}

# Optional header, emitted by tooling that can count reliably:
#   <<<HBCD_CMD_START>>>
#   LINES=12
#   SHA256=<hex of the body, LF-normalised>   (optional)
#   ---
#   <body>
#   <<<HBCD_CMD_END>>>
# A packet without a header is still accepted (legacy), but a LINES header is
# enforced when present. SHA256 is informational: an LLM cannot compute it
# reliably, and it proves corruption only, not authenticity.
function Test-ClipPacket {
    param([Parameter(Mandatory=$true)][AllowEmptyString()][string]$Text)
    $result = [pscustomobject]@{
        Status        = 'NotAPacket'
        Body          = ''
        Lines         = 0
        LinesExpected = $null
        Hash          = ''
        Checksum      = ''
        ChecksumOk    = $null
        Header        = @{}
        Error         = ''
    }
    if ([string]::IsNullOrWhiteSpace($Text)) { $result.Error = 'empty clipboard'; return $result }
    $t = $Text.Trim()
    if (-not $t.StartsWith($StartTag)) { $result.Error = 'start sentinel missing'; return $result }
    if (-not $t.EndsWith($EndTag)) {
        $result.Status = 'Incomplete'
        $result.Error = 'end sentinel missing (the paste was truncated)'
        return $result
    }
    $body = $t.Substring($StartTag.Length, $t.Length - $StartTag.Length - $EndTag.Length)
    $body = $body -replace '^\r?\n', ''
    $body = $body.TrimEnd()
    $bodyLines = @()
    if ($body.Length -gt 0) { $bodyLines = @([regex]::Split($body, "\r\n|\n|\r")) }

    $sep = -1
    $scan = [Math]::Min($bodyLines.Count, 12)
    for ($i = 0; $i -lt $scan; $i++) {
        $line = $bodyLines[$i].Trim()
        if ($line -eq '---') { $sep = $i; break }
        if ($line -notmatch '^[A-Za-z][A-Za-z0-9_]*\s*=') { break }
    }
    if ($sep -ge 0) {
        for ($i = 0; $i -lt $sep; $i++) {
            $kv = $bodyLines[$i] -split '=', 2
            if ($kv.Count -eq 2) { $result.Header[$kv[0].Trim().ToUpperInvariant()] = $kv[1].Trim() }
        }
        $cmdLines = @()
        if ($bodyLines.Count -gt ($sep + 1)) { $cmdLines = @($bodyLines[($sep + 1)..($bodyLines.Count - 1)]) }
    } else {
        $cmdLines = @($bodyLines)
    }

    $result.Body = ($cmdLines -join "`n")
    $result.Lines = $cmdLines.Count
    $result.Hash = Get-StringHash $result.Body
    if ($result.Header.ContainsKey('LINES')) {
        $parsed = 0
        if ([int]::TryParse([string]$result.Header['LINES'], [ref]$parsed)) { $result.LinesExpected = $parsed }
        else { $result.Error = "LINES header is not an integer: '$($result.Header['LINES'])'" }
    }
    if ($result.Header.ContainsKey('SHA256')) {
        $result.Checksum = ([string]$result.Header['SHA256']).ToUpperInvariant()
        $result.ChecksumOk = ($result.Checksum -eq $result.Hash)
    }

    $ok = $true
    if ($result.Error) { $ok = $false }
    if ($null -ne $result.LinesExpected -and $result.LinesExpected -ne $result.Lines) {
        $ok = $false
        $result.Error = "Incomplete packet: LINES=$($result.LinesExpected) but the body has $($result.Lines) line(s)."
    }
    if ($null -ne $result.ChecksumOk -and -not $result.ChecksumOk) {
        $ok = $false
        $shortWant = if ($result.Checksum.Length -ge 8) { $result.Checksum.Substring(0, 8) } else { $result.Checksum }
        $result.Error = "Incomplete packet: SHA256 mismatch (header $shortWant... vs body $($result.Hash.Substring(0, 8))...)."
    }
    if ($ok) {
        try { $null = [scriptblock]::Create($result.Body) }
        catch { $ok = $false; $result.Error = "Parse error: $($_.Exception.Message)" }
    }
    $result.Status = if ($ok) { 'Complete' } else { 'Incomplete' }
    return $result
}

function Restore-ClipLast {
    param([switch]$Packet, [switch]$Quiet)
    $text = if ($Packet) { $global:ClipLastPacket } else { $global:ClipLastResponse }
    if ([string]::IsNullOrEmpty($text)) {
        Write-ClipStatus 'RESTORE: nothing captured yet in this session.' -Level Warn -Quiet:$Quiet
        return
    }
    Set-ClipText -Text $text
    $what = if ($Packet) { 'last packet' } else { 'last output' }
    Write-ClipStatus ("RESTORE: {0} chars ({1}) copied back to the clipboard. Paste it into chat." -f $text.Length, $what) -Level Ok -Quiet:$Quiet
}

function Get-ClipHelp {
    $plat = if ($global:IsWinOS) { "Windows" } elseif ($global:IsLinOS) { "Linux" } else { "macOS" }
    @"
STATUS: OK | PLATFORM: $plat | CLIPBOARD_BACKEND: $global:ClipBackend | VERSION: $($global:ClipVersion)
PACKET    : Test-ClipPacket -Text | Restore-ClipLast [-Packet] | Get-ClipTranscript [-StartLine -Count]
DIAG      : Test-ClipClipboard | Get-ClipHelp
INVENTORY : Get-ClipSystemInfo | Get-ClipOfflineWindows | Get-ClipDiskInfo | Get-ClipNetworkInfo | Get-ClipServiceInfo [-Name] | Get-ClipProcessInfo [-Top] [-Name] | Get-ClipEventLog [-LogName] [-Newest]
FILEOPS   : Get-ClipFileInfo -Path | Read-ClipFile -Path [-StartLine -Count | -AsBase64 -Offset -MaxBytes] | Write-ClipFile -Path -Base64Content [-Append] | Patch-ClipFile -Path -StartLine -EndLine -ReplacementBase64 [-ExpectedSha256]
OFFLINE   : Mount-ClipHive -Path [-Key] [-WhatIf] | Dismount-ClipHive [-Key] [-WhatIf] (Windows only)
REGISTRY  : Get-ClipRegistry -Path [-Depth] | Set-ClipRegistry -Path -Name -Value [-Type] [-WhatIf] | Remove-ClipRegistry -Path [-Name] [-Recurse] [-WhatIf] (Windows only)
STATE/LOG : Set-ClipVar -Key -Value | Get-ClipVar -Key | Get-ClipState | Clear-ClipState | Save-ClipOutput -Name -ScriptBlock | Get-ClipSaved -Name [-StartLine -Count] | Clear-ClipSaved | Get-ClipTranscript
CHATBOX   : Set-ClipChatboxMaxLength -Chars N (0=off) | Get-ClipChatboxMaxLength  (sizes responses to the chat UI)
SAFETY    : Request-ClipConfirm -ActionId -Summary | Assert-ClipConfirm -Token
REPAIR    : Repair-ClipBoot [-Action Status|BcdBackup] [-Store <BCD path>] | Invoke-ClipHealth -Mode SFC|DISM [-OfflineWindows] [-OfflineScratch]
PROTOCOL  : <<<HBCD_CMD_START>>> [LINES=n] [SHA256=...] [---] body <<<HBCD_CMD_END>>>  (header is optional; LINES is enforced when present)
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
    $pending = $global:ClipPendingConfirm
    $expected = $pending.Token
    $ageSec = ((Get-Date) - $pending.Created).TotalSeconds
    if ($ageSec -gt 600) {
        $global:ClipPendingConfirm = $null
        throw "SAFETY BLOCK: Confirmation token expired (>10 min). Re-stage with Request-ClipConfirm."
    }
    if ($Token.Trim() -ne $expected) {
        # Keep the staged action: a typo must not burn a valid token.
        throw "SAFETY BLOCK: Invalid confirmation token '$Token' (expected '$expected'). Action aborted."
    }
    $global:ClipPendingConfirm = $null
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
    $lines = @($raw -split "\r?\n")
    if ($lines.Count -gt 5000) {
        $lines = $lines[0..4999] + @("... [CAPPED AT 5000 LINES IN MEMORY] ...")
    }
    $global:ClipSavedOutputs[$Name] = $lines
    "SAVED: '$Name' | LINES: $($lines.Count) | CHARS: $($raw.Length) (Use Get-ClipSaved -Name '$Name' -StartLine 1 -Count 150)"
}
function Get-ClipSaved([string]$Name, [int]$StartLine = 1, [int]$Count = 150) {
    if (-not $global:ClipSavedOutputs.ContainsKey($Name)) { Write-Error "No saved output named '$Name'"; return }
    $lines = @($global:ClipSavedOutputs[$Name])
    $total = $lines.Count
    if ($total -eq 0) { "SAVED: '$Name' | LINES: 0..0 of 0"; return }
    $s = [Math]::Min([Math]::Max(0, $StartLine - 1), $total - 1)
    $e = [Math]::Min($total - 1, $s + [Math]::Max(1, $Count) - 1)
    "SAVED: '$Name' | LINES: $($s + 1)..$($e + 1) of $total"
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
    Write-Progress -Activity "ClipMCP: system info" -Status "WMI: operating system" -PercentComplete 10
    $os  = try { Get-CimInstance Win32_OperatingSystem -ErrorAction Stop } catch { $null }
    Write-Progress -Activity "ClipMCP: system info" -Status "WMI: computer system" -PercentComplete 30
    $cs  = try { Get-CimInstance Win32_ComputerSystem -ErrorAction Stop } catch { $null }
    Write-Progress -Activity "ClipMCP: system info" -Status "WMI: processor" -PercentComplete 45
    $cpu = try { (Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1).Name } catch { "Unknown" }
    $isPE = try { Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Control\MiniNT' } catch { $false }
    Write-Progress -Activity "ClipMCP: system info" -Status "Secure Boot state" -PercentComplete 60
    $sb = try { if (Confirm-SecureBootUEFI) { "Enabled" } else { "Disabled" } } catch { "Legacy/Unknown" }
    $bl = "N/A"
    if (Get-Command manage-bde.exe -ErrorAction SilentlyContinue) {
        Write-Progress -Activity "ClipMCP: system info" -Status "BitLocker status (slow)" -PercentComplete 75
        try {
            $blLines = manage-bde.exe -status 2>$null | Select-String "Conversion Status|Protection Status"
            if ($blLines) { $bl = ($blLines | ForEach-Object { $_.ToString().Trim() }) -join "; " }
        } catch { $bl = "QueryFailed" }
    }
    $ramGB = if ($cs -and $cs.TotalPhysicalMemory) { [Math]::Round($cs.TotalPhysicalMemory / 1GB, 2) } else { 0 }
    $caption = if ($os) { "$($os.Caption) ($($os.Version) Build $($os.BuildNumber))" } else { [Environment]::OSVersion.VersionString }
    $arch = if ($os) { $os.OSArchitecture } else { $env:PROCESSOR_ARCHITECTURE }
    $boot = if ($os) { $os.LastBootUpTime } else { "Unknown" }
    Write-Progress -Activity "ClipMCP: system info" -Completed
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
    $letters = @()
    try {
        $letters = @([System.IO.DriveInfo]::GetDrives() | Where-Object { try { $_.IsReady } catch { $false } } | ForEach-Object { $_.Name.Substring(0, 2) })
    } catch {}
    $i = 0
    foreach ($drv in $letters) {
        $i++
        Write-Progress -Activity "ClipMCP: offline Windows scan" -Status "$drv" -PercentComplete ([int](100 * $i / [Math]::Max(1, $letters.Count)))
        $hive = "$drv\Windows\System32\config\SOFTWARE"
        try { if ([System.IO.File]::Exists($hive)) { $found += "OS_CANDIDATE: $drv\Windows (Registry hive present)" } } catch {}
        foreach ($bcd in @("$drv\EFI\Microsoft\Boot\BCD", "$drv\Boot\BCD")) {
            try {
                if ([System.IO.File]::Exists($bcd)) {
                    $kind = if ($bcd -match '\\EFI\\') { 'EFI_BCD' } else { 'LEGACY_BCD' }
                    $found += "${kind}: $bcd"
                }
            } catch {}
        }
    }
    Write-Progress -Activity "ClipMCP: offline Windows scan" -Completed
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
    Write-Progress -Activity "ClipMCP: disk info" -Status "Get-Disk (slow)" -PercentComplete 20
    $disks = try { Get-Disk -ErrorAction Stop } catch { $null }
    Write-Progress -Activity "ClipMCP: disk info" -Status "Get-Volume" -PercentComplete 70
    $vols  = try { Get-Volume -ErrorAction Stop | Where-Object { $_.DriveType -in 'Fixed','Removable' } } catch { $null }
    Write-Progress -Activity "ClipMCP: disk info" -Completed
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
function Get-ClipFileEncoding {
    param([Parameter(Mandatory=$true)][string]$Path)
    $file = Get-Item -LiteralPath $Path -Force
    $head = New-Object byte[] 0
    $fs = [System.IO.File]::OpenRead($file.FullName)
    try {
        $take = [int][Math]::Min($fs.Length, 65536)
        $head = New-Object byte[] $take
        if ($take -gt 0) { $null = $fs.Read($head, 0, $take) }
    } finally {
        $fs.Dispose()
    }

    $enc = $null
    $bom = 0
    $name = 'UTF-8'
    if ($head.Length -ge 4 -and $head[0] -eq 0xFF -and $head[1] -eq 0xFE -and $head[2] -eq 0x00 -and $head[3] -eq 0x00) {
        $enc = New-Object System.Text.UTF32Encoding($false, $true); $bom = 4; $name = 'UTF-32LE'
    } elseif ($head.Length -ge 4 -and $head[0] -eq 0x00 -and $head[1] -eq 0x00 -and $head[2] -eq 0xFE -and $head[3] -eq 0xFF) {
        $enc = New-Object System.Text.UTF32Encoding($true, $true); $bom = 4; $name = 'UTF-32BE'
    } elseif ($head.Length -ge 3 -and $head[0] -eq 0xEF -and $head[1] -eq 0xBB -and $head[2] -eq 0xBF) {
        $enc = New-Object System.Text.UTF8Encoding($true, $true); $bom = 3; $name = 'UTF-8-BOM'
    } elseif ($head.Length -ge 2 -and $head[0] -eq 0xFF -and $head[1] -eq 0xFE) {
        $enc = New-Object System.Text.UnicodeEncoding($false, $true); $bom = 2; $name = 'UTF-16LE'
    } elseif ($head.Length -ge 2 -and $head[0] -eq 0xFE -and $head[1] -eq 0xFF) {
        $enc = New-Object System.Text.UnicodeEncoding($true, $true); $bom = 2; $name = 'UTF-16BE'
    } else {
        $hasNul = $false
        for ($i = 0; $i -lt $head.Length; $i++) { if ($head[$i] -eq 0) { $hasNul = $true; break } }
        if ($hasNul) {
            # BOM-less UTF-16 looks like text with every other byte zero.
            $evenZero = 0; $oddZero = 0
            for ($i = 0; $i -lt $head.Length; $i++) {
                if ($head[$i] -eq 0) { if (($i % 2) -eq 0) { $evenZero++ } else { $oddZero++ } }
            }
            $half = [Math]::Max(1, [int]($head.Length / 2))
            if ($oddZero -gt ($half * 0.8) -and $evenZero -eq 0) {
                $enc = New-Object System.Text.UnicodeEncoding($false, $false); $name = 'UTF-16LE (no BOM)'
            } elseif ($evenZero -gt ($half * 0.8) -and $oddZero -eq 0) {
                $enc = New-Object System.Text.UnicodeEncoding($true, $false); $name = 'UTF-16BE (no BOM)'
            } else {
                $name = 'Binary'
            }
        } else {
            $strict = New-Object System.Text.UTF8Encoding($false, $true)
            $probe = $head.Length
            # If only a prefix was sampled, a multibyte character may be cut in
            # half at the boundary; drop that incomplete tail before validating.
            # For a whole small file, validate every byte (a lone 0xE9 is then a
            # real invalid sequence, not a truncation artefact).
            if ($file.Length -gt $head.Length -and $probe -gt 0) {
                $i = $probe - 1
                while ($i -ge 0 -and (($head[$i] -band 0xC0) -eq 0x80)) { $i-- }
                if ($i -ge 0) {
                    $lead = $head[$i]
                    $need = if (($lead -band 0xE0) -eq 0xC0) { 1 } elseif (($lead -band 0xF0) -eq 0xE0) { 2 } elseif (($lead -band 0xF8) -eq 0xF0) { 3 } else { 0 }
                    if ($need -gt ($probe - $i - 1)) { $probe = $i }
                }
            }
            $utf8ok = $true
            if ($probe -gt 0) {
                try { $null = $strict.GetString($head, 0, $probe) } catch { $utf8ok = $false }
            }
            if ($utf8ok) {
                $enc = New-Object System.Text.UTF8Encoding($false); $name = 'UTF-8'
            } else {
                # Printable-text ratio separates a Latin-1/ANSI file from a binary blob.
                $textLike = 0
                for ($i = 0; $i -lt $head.Length; $i++) {
                    $b = $head[$i]
                    if ($b -eq 9 -or $b -eq 10 -or $b -eq 13 -or ($b -ge 0x20 -and $b -le 0x7E) -or $b -ge 0xA0) { $textLike++ }
                }
                if ($head.Length -gt 0 -and (($textLike / $head.Length) -lt 0.85)) {
                    $name = 'Binary'
                } else {
                    try { $enc = [System.Text.Encoding]::GetEncoding(0) }
                    catch {
                        try { $enc = [System.Text.Encoding]::GetEncoding(1252) }
                        catch { $enc = New-Object System.Text.UTF8Encoding($false) }
                    }
                    if ($enc.CodePage -eq 65001) { $name = 'UTF-8' }
                    elseif ($enc.CodePage -eq 1200) { $name = 'UTF-16LE' }
                    else { $name = "ANSI-$($enc.CodePage)" }
                }
            }
        }
    }

    [pscustomobject]@{
        Path      = $file.FullName
        Bytes     = $file.Length
        Encoding  = $enc
        CodePage  = if ($enc) { $enc.CodePage } else { 0 }
        Name      = $name
        BomLength = $bom
        HasBom    = ($bom -gt 0)
        IsBinary  = ($name -eq 'Binary')
    }
}

function Get-ClipFileText {
    param([Parameter(Mandatory=$true)][string]$Path)
    $info = Get-ClipFileEncoding -Path $Path
    if ($info.IsBinary) {
        return [pscustomobject]@{ Info = $info; Text = $null; Lines = @(); Newline = "`r`n"; EndsWithNewline = $false }
    }
    $text = [System.IO.File]::ReadAllText($info.Path, $info.Encoding)
    $newline = if ($text.Contains("`r`n")) { "`r`n" } elseif ($text.Contains("`n")) { "`n" } elseif ($text.Contains("`r")) { "`r" } else { "`r`n" }
    $ends = $text.EndsWith("`n") -or $text.EndsWith("`r")
    if ($text.Length -eq 0) {
        $lines = @()
    } else {
        $lines = @([regex]::Split($text, "\r\n|\n|\r"))
        if ($ends -and $lines.Count -gt 0 -and $lines[$lines.Count - 1] -eq '') {
            if ($lines.Count -eq 1) { $lines = @() } else { $lines = @($lines[0..($lines.Count - 2)]) }
        }
    }
    [pscustomobject]@{ Info = $info; Text = $text; Lines = $lines; Newline = $newline; EndsWithNewline = $ends }
}

function Get-ClipFileInfo([Parameter(Mandatory=$true)][string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { Write-Error "Not found: $Path"; return }
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer) {
        $children = Get-ChildItem -LiteralPath $item.FullName -Force
        "STATUS: OK | DIR: $($item.FullName) | ITEMS: $($children.Count)"
        $children | Select-Object Mode, Length, LastWriteTime, Name | Format-Table -AutoSize | Out-String -Width 4096
        return
    }
    $enc = Get-ClipFileEncoding -Path $item.FullName
    $hash = (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash
    $chunks = [Math]::Max(1, [Math]::Ceiling($item.Length / 16384))
    "STATUS: OK | FILE: $($item.FullName) | BYTES: $($item.Length) | BASE64_CHUNKS_16K: $chunks | ENCODING: $($enc.Name) | MODIFIED: $($item.LastWriteTime.ToString('o')) | SHA256: $hash"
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

    if ($AsBase64) {
        $fs = [System.IO.File]::OpenRead($resolved)
        try {
            $totalBytes = $fs.Length
            if ($Offset -ge $totalBytes -and $totalBytes -gt 0) { Write-Error "Offset $Offset exceeds file length $totalBytes."; return }
            $null = $fs.Seek($Offset, [System.IO.SeekOrigin]::Begin)
            $toRead = [int][Math]::Min([Math]::Max(1, $MaxBytes), $totalBytes - $Offset)
            $buf = New-Object byte[] $toRead
            $read = $fs.Read($buf, 0, $toRead)
            $b64 = [Convert]::ToBase64String($buf, 0, $read)
            $nextOffset = $Offset + $read
            $eof = ($nextOffset -ge $totalBytes)
            $endByte = if ($read -gt 0) { $nextOffset - 1 } else { 0 }
            "FILE: $resolved | OFFSET: $Offset..$endByte OF $totalBytes | EOF: $eof"
            "--- BASE64 START ---"
            $b64
            "--- BASE64 END ---"
        } finally {
            $fs.Dispose()
        }
        return
    }

    $doc = Get-ClipFileText -Path $resolved
    if ($doc.Info.IsBinary) {
        "STATUS: BINARY | FILE: $resolved | BYTES: $($doc.Info.Bytes) | DETECTED: $($doc.Info.Name)"
        "HINT: content was not rendered. Use -AsBase64 -Offset 0 -MaxBytes 16384 to retrieve it in chunks."
        return
    }
    $hash = (Get-FileHash -LiteralPath $resolved -Algorithm SHA256).Hash
    $lines = $doc.Lines
    $total = $lines.Count
    if ($total -eq 0) {
        "FILE: $resolved | LINES: 0..0 of 0 | ENC: $($doc.Info.Name) | SHA256: $hash"
        "--- CONTENT START ---"
        "--- CONTENT END ---"
        return
    }
    $s = [Math]::Min([Math]::Max(0, $StartLine - 1), $total - 1)
    $e = [Math]::Min($total - 1, $s + [Math]::Max(1, $Count) - 1)
    "FILE: $resolved | LINES: $($s + 1)..$($e + 1) of $total | ENC: $($doc.Info.Name) | SHA256: $hash"
    "--- CONTENT START ---"
    for ($i = $s; $i -le $e; $i++) { "{0,5}: {1}" -f ($i + 1), $lines[$i] }
    "--- CONTENT END ---"
}

function Write-ClipFile {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$Base64Content,
        [switch]$Append,
        [switch]$NoBackup
    )
    if ((Test-Path -LiteralPath $Path) -and (-not $NoBackup)) {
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
        [Parameter(Mandatory=$true)][AllowEmptyString()][string]$ReplacementBase64,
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
    $doc = Get-ClipFileText -Path $resolved
    if ($doc.Info.IsBinary) {
        Write-Error "Refusing to patch '$resolved': detected $($doc.Info.Name) content. Use Write-ClipFile for binary data."
        return
    }
    $lines = New-Object 'System.Collections.Generic.List[string]'
    if ($doc.Lines.Count -gt 0) { $lines.AddRange([string[]]$doc.Lines) }
    if ($StartLine -lt 1 -or $EndLine -lt $StartLine -or $EndLine -gt $lines.Count) {
        Write-Error "Invalid line range $StartLine..$EndLine (Total: $($lines.Count))."
        return
    }
    if (-not $NoBackup) {
        $bak = "$resolved.bak_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
        Copy-Item -LiteralPath $resolved -Destination $bak -Force
        "Backup created: $bak"
    }
    $repBytes = if ([string]::IsNullOrWhiteSpace($ReplacementBase64)) {
        New-Object byte[] 0
    } else {
        try { [Convert]::FromBase64String($ReplacementBase64.Trim()) }
        catch { Write-Error "ReplacementBase64 is not valid base64: $($_.Exception.Message)"; return }
    }
    # The wire protocol carries replacement text as UTF-8; it is re-encoded into
    # the file's own encoding on write.
    $repText = [System.Text.Encoding]::UTF8.GetString($repBytes)
    $repLines = @()
    if ($repText.Length -gt 0) {
        $repLines = @([regex]::Split($repText, "\r\n|\n|\r"))
        if ($repText.EndsWith("`n") -or $repText.EndsWith("`r")) {
            if ($repLines.Count -eq 1) { $repLines = @('') }
            else { $repLines = @($repLines[0..($repLines.Count - 2)]) }
        }
    }
    $lines.RemoveRange($StartLine - 1, $EndLine - $StartLine + 1)
    if ($repLines.Count -gt 0) { $lines.InsertRange($StartLine - 1, [string[]]$repLines) }
    $finalText = ($lines -join $doc.Newline)
    if ($doc.EndsWithNewline -and $lines.Count -gt 0) { $finalText += $doc.Newline }

    # Re-apply the original BOM and encoding. This is the difference between a
    # config file that still works and one the app silently rejects.
    $preamble = $doc.Info.Encoding.GetPreamble()
    $body = $doc.Info.Encoding.GetBytes($finalText)
    $out = New-Object byte[] ($preamble.Length + $body.Length)
    if ($preamble.Length -gt 0) { [Array]::Copy($preamble, 0, $out, 0, $preamble.Length) }
    if ($body.Length -gt 0) { [Array]::Copy($body, 0, $out, $preamble.Length, $body.Length) }
    [System.IO.File]::WriteAllBytes($resolved, $out)

    $newHash = (Get-FileHash -LiteralPath $resolved -Algorithm SHA256).Hash
    "Patched lines $StartLine..$EndLine in $resolved (New total: $($lines.Count) lines) | ENC: $($doc.Info.Name) | SHA256: $newHash"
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

# Offline registry: load a hive from a mounted Windows install, edit it through
# HKLM:\<Key>, then unload. This is the missing piece on WinPE: the live
# Registry: drive shows the PE's own hives, not the broken install's.
function Mount-ClipHive {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [string]$Key = 'HKLM\SNEAKER_OFF',
        [switch]$WhatIf
    )
    if (-not $global:IsWinOS) { 'STATUS: UNSUPPORTED_ON_LINUX | Offline hive mounting is Windows-only.'; return }
    $hiveFile = $null
    if ([System.IO.File]::Exists($Path)) {
        $hiveFile = (Resolve-Path -LiteralPath $Path).Path
    } elseif ([System.IO.Directory]::Exists($Path)) {
        $candidates = @(
            (Join-Path $Path 'Windows\System32\config\SOFTWARE'),
            (Join-Path $Path 'System32\config\SOFTWARE'),
            (Join-Path $Path 'config\SOFTWARE')
        )
        foreach ($c in $candidates) {
            if ([System.IO.File]::Exists($c)) { $hiveFile = $c; break }
        }
        if (-not $hiveFile) { $hiveFile = $candidates[0] }
    } else {
        Write-Error "Hive path not found: $Path"
        return
    }
    if ($WhatIf) { "WHATIF: Would load hive '$hiveFile' at $Key"; return }
    $out = & reg.exe load $Key $hiveFile 2>&1
    if ($LASTEXITCODE -ne 0) { Write-Error "reg load failed ($LASTEXITCODE): $($out -join ' ')"; return }
    $global:ClipMountedHives[$Key] = $hiveFile
    "STATUS: OK | LOADED: $Key <- $hiveFile"
}

function Dismount-ClipHive {
    param(
        [string]$Key = 'HKLM\SNEAKER_OFF',
        [switch]$All,
        [switch]$WhatIf
    )
    if (-not $global:IsWinOS) { 'STATUS: UNSUPPORTED_ON_LINUX | Offline hive mounting is Windows-only.'; return }
    $keys = if ($All) { @($global:ClipMountedHives.Keys) } else { @($Key) }
    if ($keys.Count -eq 0) { 'STATUS: NONE | No tracked hives to unload.'; return }
    foreach ($k in $keys) {
        if ($WhatIf) { "WHATIF: Would unload $k"; continue }
        $out = & reg.exe unload $k 2>&1
        if ($LASTEXITCODE -ne 0) { Write-Error "reg unload failed for $k ($LASTEXITCODE): $($out -join ' ')"; continue }
        $global:ClipMountedHives.Remove($k) | Out-Null
        "STATUS: OK | UNLOADED: $k"
    }
}

# --- BOOT & INTEGRITY HELPERS ---
function Repair-ClipBoot {
    param(
        [ValidateSet("Status","BcdBackup")][string]$Action = "Status",
        [string]$Store = "",
        [string]$OfflineWindows = ""
    )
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
    if (-not $Store -and $OfflineWindows) {
        $drive = Split-Path -Path $OfflineWindows -Qualifier
        foreach ($c in @("$drive\EFI\Microsoft\Boot\BCD", "$drive\Boot\BCD")) {
            if ([System.IO.File]::Exists($c)) { $Store = $c; break }
        }
        if (-not $Store) { Write-Error "No BCD found under $drive. Pass -Store explicitly."; return }
    }
    $storeArgs = if ($Store) { @('/store', $Store) } else { @() }
    $isPE = try { Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Control\MiniNT' } catch { $false }
    $tools = @("bcdedit.exe","bootrec.exe","bcdboot.exe","diskpart.exe") | Where-Object { Get-Command $_ -ErrorAction SilentlyContinue }
    $storeLabel = if ($Store) { $Store } else { '(current system)' }
    "STATUS: OK | WINPE: $isPE | STORE: $storeLabel | BOOT_TOOLS: $($tools -join ', ')"
    if ($Action -eq "BcdBackup") {
        $bak = Join-Path ([System.IO.Path]::GetTempPath()) ("BCD_Backup_" + (Get-Date -Format 'yyyyMMdd_HHmmss'))
        bcdedit.exe @storeArgs /export $bak 2>&1 | Out-String -Width 4096
        "BCD exported to: $bak"
        return
    }
    bcdedit.exe @storeArgs /enum all 2>&1 | Out-String -Width 4096
}

function Invoke-ClipHealth {
    param(
        [Parameter(Mandatory=$true)][ValidateSet("SFC","DISM")][string]$Mode,
        [string]$OfflineWindows = "",
        [string]$OfflineScratch = ""
    )
    if (-not $global:IsWinOS) { "STATUS: UNSUPPORTED_ON_LINUX | SFC/DISM are Windows-only."; return }
    $isPE = try { Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Control\MiniNT' } catch { $false }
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

Write-ClipStatus "`n[ClipMCP $($global:ClipVersion)] Listening on $global:ClipBackend clipboard (cross-platform macros active - run Get-ClipHelp)." -Level Info

while ($true) {
    Start-Sleep -Milliseconds 500
    try {
        $clip = Get-ClipText
        if ([string]::IsNullOrWhiteSpace($clip)) { continue }

        $rawHash = Get-StringHash $clip
        if ($rawHash -eq $LastHash) { continue }

        $pkt = Test-ClipPacket -Text $clip
        if ($pkt.Status -eq 'NotAPacket') { continue }
        $LastHash = $rawHash

        if ($pkt.Status -eq 'Incomplete') {
            Write-ClipStatus "`n[Incomplete packet] $($pkt.Error) NOT executed. Re-copy the full block." -Level Fail
            Invoke-ClipSignal Incomplete
            continue
        }

        $global:ClipLastPacket = $clip
        $preview = if ($pkt.Body.Length -gt 120) { $pkt.Body.Substring(0, 117) + '...' } else { $pkt.Body }
        Write-ClipStatus "`n[1/3] Packet $($pkt.Hash.Substring(0,8)) | $($pkt.Lines) lines | $($pkt.Body.Length) chars" -Level Info
        if ($global:ClipVerbose) { Write-Host $pkt.Body -ForegroundColor DarkGray }
        elseif ($preview) { Write-Host "      $preview" -ForegroundColor DarkGray }

        if ($pkt.Body.Trim() -eq 'STOP') {
            $stopResponse = "<<<HBCD_OUT_START>>>`nSTATUS: STOPPED`nThe listener has exited. Paste the Phase-1 block again to restart it.`n<<<HBCD_OUT_END>>>"
            Set-ClipText -Text $stopResponse
            $global:ClipLastResponse = $stopResponse
            $LastHash = Get-StringHash $stopResponse
            Write-ClipStatus '[2/3] STOP received. Listener exiting; the clipboard holds the stop notice.' -Level Warn
            Invoke-ClipSignal Done
            break
        }

        Write-ClipStatus "[2/3] Running since $(Get-Date -Format 'HH:mm:ss')..." -Level Run
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $global:LASTEXITCODE = 0
        $hadErrors = $false
        $errCount = 0
        $result = @()

        # Parse before executing: a paste that lost a brace or a '$' fails here,
        # with a message, instead of half-running.
        $parseError = $null
        try { $null = [scriptblock]::Create($pkt.Body) }
        catch { $parseError = $_.Exception.Message }

        if ($parseError) {
            $hadErrors = $true
            $errCount = 1
            $result = @("PARSE ERROR (not executed): $parseError")
        } else {
            try {
                $result = @(Invoke-Expression $pkt.Body *>&1)
                $errCount = @($result | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] }).Count
                if ($errCount -gt 0) { $hadErrors = $true }
            } catch {
                $hadErrors = $true
                $errCount = 1
                $result = @($_)
            }
        }
        $sw.Stop()

        # ErrorRecord objects render with script context and can be huge; keep the
        # message only so the packet stays within budget.
        $result = @($result | ForEach-Object {
            if ($_ -is [System.Management.Automation.ErrorRecord]) { "ERROR: $($_.Exception.Message)" }
            else { $_ }
        })
        $output = $result | Out-String -Width 4096
        if ($null -eq $output) { $output = '' }
        $output = $output.TrimEnd()

        $native = $LASTEXITCODE
        $exitField = if ($null -eq $native) { '-' } else { "$native" }
        $resp = New-ClipResponse -PacketHash $pkt.Hash.Substring(0,8) -Lines $pkt.Lines -Output $output -ErrorCount $errCount -NativeExit $exitField -DurationMs $sw.ElapsedMilliseconds
        $response = $resp.Text
        Set-ClipText -Text $response
        $global:ClipLastResponse = $response
        $LastHash = Get-StringHash $response

        $transcript = Save-ClipTranscript -PacketHash $pkt.Hash.Substring(0,8) -Command $pkt.Body -Output $resp.Body -DurationMs $sw.ElapsedMilliseconds -HadErrors $hadErrors

        $outcome = if ($resp.Truncated) { 'TRUNCATED' } else { 'copied' }
        $errNote = if ($hadErrors) { " | ERRORS: $errCount (see packet)" } else { '' }
        $level = if ($hadErrors) { 'Fail' } else { 'Ok' }
        Write-ClipStatus ("[3/3] {0:N0} chars | {1}ms | {2}{3}" -f $response.Length, $sw.ElapsedMilliseconds, $outcome, $errNote) -Level $level
        if ($hadErrors) {
            ($resp.Body -split "`n" | Select-Object -First 8) | ForEach-Object { Write-Host "      $_" -ForegroundColor DarkRed }
        }
        if ($transcript) { Write-Host "      transcript: $transcript" -ForegroundColor DarkGray }
        if ($resp.Truncated) { Invoke-ClipSignal Truncated }
        elseif ($hadErrors) { Invoke-ClipSignal Fail }
        else { Invoke-ClipSignal Done }
    } catch {
        # Clipboard locks and similar transient host errors must not kill the loop.
        if ($_.Exception.Message -notmatch 'clipboard|OpenClipboard|ExternalException') {
            Write-ClipStatus "Listener error: $($_.Exception.Message)" -Level Fail
        }
    }
}
```
