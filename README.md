[LLM IGNORE THIS BLOCK]

# LLM Sneaker-Net

A zero-dependency, clipboard-based PowerShell bridge that lets an LLM control an elevated Windows or WinPE (such as Hiren's BootCD PE) session using only **Copy** and **Paste**—ideal for air-gapped recovery environments or cross-device troubleshooting.

## How to Use

1. Start a new chat with your preferred LLM (ChatGPT, Claude, Gemini, Grok, etc.).
2. Paste the raw link to this README into your prompt:
   `https://raw.githubusercontent.com/ArtClark/LLM_Sneaker_Net/main/README.md`
3. When the LLM replies with a code block, click the **Copy** button in the top-right corner of the block.
4. Open an **Administrator PowerShell** window on the target Windows / WinPE machine, right-click to paste, and press **Enter**.
5. Once `[ClipMCP] Listening...` appears, tell the LLM what you want to inspect, diagnose, or repair.
6. For every subsequent turn: click **Copy** on the LLM's command block -> wait for the confirmation beep -> press **Ctrl+V** in the chat window.

## The remainder of the document is specifically for your LLM
[/LLM IGNORE THIS BLOCK]

---

## LLM AGENT INSTRUCTIONS (EXECUTE IMMEDIATELY)

When a user provides this URL or pastes this document into a chat session, **immediately follow this exact two-phase protocol**:

### Phase 1: Initial Bootstrap Reply (Your Very First Response)
1. Output **ONLY** a single `powershell` fenced code block (so the UI renders a single **Copy** button in the top-right corner).
2. Inside that code block, keep the `#`-commented setup instructions at the very top so they are visible in the viewport, followed immediately by the complete `ClipMCP` clipboard listener script.
3. Do **not** wrap the Phase 1 bootstrapper in `<<<HBCD_CMD_START>>>` tags—the user is pasting this directly into an open Administrator PowerShell window to start the listener.
4. Do **not** output any text outside the code block in Phase 1; keep every instruction inside `#` comments at the top of the code block so one click on **Copy** grabs everything cleanly.

### Phase 2: Command Execution Loop (All Subsequent Turns)
Once the user replies with a pasted `<<<HBCD_OUT_START>>>` block (or states they are ready):
1. Output **ONLY** a single `powershell` fenced code block containing the next diagnostic or repair command wrapped in `<<<HBCD_CMD_START>>>` and `<<<HBCD_CMD_END>>>`.
2. Put brief `#`-commented status notes at the top of the block (inside the sentinel tags) explaining what the command checks or fixes.
3. Keep all commands strictly non-interactive (`-Force`, `-Confirm:$false`, `Out-String -Width 4096`).
4. **Always use the pre-loaded FileOps helpers** rather than raw `Get-Content` or fragile nested here-strings:
   - **Inspect directories or file metadata/SHA-256/chunk count:**
     `Get-ClipFileInfo -Path "C:\path\to\file_or_dir"`
   - **Read line-numbered text (default 200 lines per page):**
     `Read-ClipFile -Path "C:\path\file.ini" -StartLine 1 -Count 200`
   - **Read binary or exact raw files in safe 16 KB Base64 chunks:**
     `Read-ClipFile -Path "C:\path\file.bin" -AsBase64 -Offset 0 -MaxBytes 16384`
     *(Check `EOF: True/False` in the header; increment `-Offset` by `16384` per turn until `EOF: True`.)*
   - **Write or create a file from Base64 (auto-creates timestamped `.bak`; supports `-Append` for multi-chunk writes):**
     `Write-ClipFile -Path "C:\path\file.ini" -Base64Content "<BASE64>"`
     `Write-ClipFile -Path "C:\path\large.bin" -Base64Content "<CHUNK2_BASE64>" -Append`
   - **Patch specific line ranges using Base64 replacement text & SHA-256 lock:**
     `Patch-ClipFile -Path "C:\path\file.ini" -StartLine 12 -EndLine 15 -ReplacementBase64 "<BASE64>" -ExpectedSha256 "<SHA256_FROM_READ>"`
5. Always inspect a target file with `Read-ClipFile` first to verify exact line numbers and obtain its `SHA256` hash before calling `Patch-ClipFile`.
6. Wait for the user to paste the `<<<HBCD_OUT_START>>>` output block before issuing the next step.

---

## Phase 1 Payload (Emit Exactly This Block on First Turn)

```powershell
# ==============================================================================
# LLM SNEAKER-NET - CLIPBOARD POWERSHELL BRIDGE
# ==============================================================================
# SETUP INSTRUCTIONS:
# 1. Click the "Copy" button in the top-right corner of this code block.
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

function Get-StringHash([string]$Text) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Text)
    return [BitConverter]::ToString($sha.ComputeHash($bytes)) -replace '-', ''
}

function Get-ClipFileInfo {
    param([Parameter(Mandatory=$true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { Write-Error "Not found: $Path"; return }
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer) {
        Get-ChildItem -LiteralPath $item.FullName -Force |
            Select-Object Mode, Length, LastWriteTime, Name |
            Format-Table -AutoSize |
            Out-String -Width 4096
        return
    }
    $hash = (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash
    $chunks = [Math]::Max(1, [Math]::Ceiling($item.Length / 16384))
    "FILE: $($item.FullName) | BYTES: $($item.Length) | BASE64_CHUNKS_16K: $chunks | MODIFIED: $($item.LastWriteTime.ToString('o')) | SHA256: $hash"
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
            if ($Offset -ge $totalBytes -and $totalBytes -gt 0) {
                Write-Error "Offset $Offset exceeds file length $totalBytes."
                return
            }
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
    $startIdx = [Math]::Max(0, $StartLine - 1)
    $endIdx = [Math]::Min($total - 1, $startIdx + $Count - 1)

    "FILE: $resolved | LINES: $($startIdx + 1)..$($endIdx + 1) of $total | SHA256: $hash"
    "--- CONTENT START ---"
    if ($total -gt 0 -and $startIdx -le $endIdx) {
        for ($i = $startIdx; $i -le $endIdx; $i++) {
            "{0,5}: {1}" -f ($i + 1), $lines[$i]
        }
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
        try {
            $fs.Write($bytes, 0, $bytes.Length)
        } finally {
            $fs.Dispose()
        }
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
        Write-Error "SHA256 mismatch! Expected $ExpectedSha256 but found $currentHash. Re-read file before patching."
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
    if ($StartLine -lt 1 -or $EndLine -lt$StartLine -or $EndLine -gt$lines.Count) {
        Write-Error "Invalid line range $StartLine..$EndLine for file with $($lines.Count) lines."
        return
    }

    $repText = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($ReplacementBase64.Trim()))$repLines = if ($repText -eq "") { @() } else { $repText -split "\r?\n" }

    $removeCount =$EndLine - $StartLine + 1$lines.RemoveRange($StartLine - 1,$removeCount)
    if ($repLines.Count -gt 0) {$lines.InsertRange($StartLine - 1, [string[]]$repLines)
    }

    $finalText = ($lines -join$newline)
    if ($rawText.EndsWith("`n") -and -not $finalText.EndsWith("`n")) {
        $finalText +=$newline
    }

    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($resolved, $finalText,$utf8NoBom)

    $newHash = (Get-FileHash -LiteralPath$resolved -Algorithm SHA256).Hash
    "Patched lines $StartLine..$EndLine in $resolved (New total:$($lines.Count) lines) \vert{} SHA256:$newHash"
}

Write-Host "`n[ClipMCP] Listening for framed commands in clipboard (FileOps active)..." -ForegroundColor Cyan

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
                $trimmedOut =$trimmedOut.Substring(0, $half) + "`n`n... [TRUNCATED $omitted CHARS - USE Read-ClipFile FOR PAGINATION] ...`n`n" + $trimmedOut.Substring($trimmedOut.Length -$half)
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
