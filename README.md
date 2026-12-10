<LLM IGNORE THIS BLOCK>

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

</LLM IGNORE THIS BLOCK>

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
4. Never use raw `Get-Content` on large files or fragile nested here-strings to edit files; use the pre-loaded helpers (`Read-ClipFile`, `Write-ClipFile`, `Patch-ClipFile`).
5. Wait for the user to paste the `<<<HBCD_OUT_START>>>` output block before issuing the next step.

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

function Read-ClipFile {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [int]$StartLine = 1,
        [int]$Count = 200,
        [switch]$AsBase64
    )
    if (-not (Test-Path -LiteralPath $Path)) { Write-Error "File not found: $Path"; return }
    $resolved = (Resolve-Path -LiteralPath $Path).Path
    $hash = (Get-FileHash -LiteralPath $resolved -Algorithm SHA256).Hash

    if ($AsBase64) {
        $bytes = [System.IO.File]::ReadAllBytes($resolved)
        $b64 = [Convert]::ToBase64String($bytes)
        "FILE: $resolved | BYTES: $($bytes.Length) | SHA256: $hash"
        "--- BASE64 START ---"
        $b64
        "--- BASE64 END ---"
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
    [System.IO.File]::WriteAllBytes($Path, $bytes)
    $newHash = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
    "Wrote $($bytes.Length) bytes to $Path | SHA256: $newHash"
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

Write-Host "`n[ClipMCP] Listening for framed commands in clipboard..." -ForegroundColor Cyan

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
                $trimmedOut =$trimmedOut.Substring(0, $half) + "`n`n... [TRUNCATED $omitted CHARS - USE Read-ClipFile WITH -StartLine/-Count FOR PAGINATION] ...`n`n" + $trimmedOut.Substring($trimmedOut.Length -$half)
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
