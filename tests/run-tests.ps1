# =============================================================================
# LLM Sneaker-Net - unit / contract test suite
# =============================================================================
# Zero dependencies, Windows PowerShell 5.1 compatible.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-tests.ps1
#
# The payload under test is extracted from the Phase-1 fenced block in
# README.md, exactly the text an LLM is told to emit. Tests are black-box
# against the resulting functions, so a change to the README is picked up
# automatically. Point -PayloadPath at a local README if it is newer than main.
#
# Status legend:
#   PASS   desired behaviour holds
#   FAIL   regression - fix the code
#   XFAIL  a known bug still reproduces (the test asserts the DESIRED state)
#   XPASS  a known bug no longer reproduces - remove its -KnownBug marker
#   SPEC   a requested feature is still missing (asserts the DESIRED state)
#   XSPEC  a requested feature now exists - remove its -Spec marker
#   SKIP   not applicable here (elevation / opt-in / platform)
#
# Exit code is 1 only when a normal test FAILs (or, with -StrictSpec, when any
# XFAIL/SPEC/XPASS/XSPEC remains). Nothing here touches the clipboard, the
# registry (outside -WhatIf / a HKCU test key), SFC/DISM, or bcdedit unless you
# pass -IncludeClipboard / -IncludeIntegration.
# =============================================================================

[CmdletBinding()]
param(
    [string]$PayloadPath = '',
    [switch]$IncludeSlow,
    [switch]$IncludeClipboard,
    [switch]$IncludeIntegration,
    [switch]$StrictSpec
)

if ([string]::IsNullOrWhiteSpace($PayloadPath)) {
    $here = Split-Path -Parent $MyInvocation.MyCommand.Path
    $PayloadPath = Join-Path $here '..\README.md'
}

$ErrorActionPreference = 'Continue'
$script:Results = @()
$script:Suite   = ''
$script:Root    = Join-Path $env:TEMP ('sneaker-tests-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $script:Root -Force | Out-Null

# ---------------------------------------------------------------------------
# Harness
# ---------------------------------------------------------------------------
function Add-Result {
    param($Suite, $Name, $Status, $Ms, $Detail)
    $script:Results += [pscustomobject]@{ Suite = $Suite; Name = $Name; Status = $Status; Ms = $Ms; Detail = $Detail }
}

function Describe([string]$Name) {
    $script:Suite = $Name
    Write-Host ("`n== {0} ==" -f $Name) -ForegroundColor Cyan
}

function It {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][scriptblock]$Body,
        [switch]$KnownBug,
        [switch]$Spec,
        [switch]$Skip
    )
    if ($Skip) {
        Add-Result $script:Suite $Name 'SKIP' 0 ''
        Write-Host ("  [{0,-5}] {1}" -f 'SKIP', $Name) -ForegroundColor DarkGray
        return
    }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $err = $null
    try { & $Body } catch { $err = $_.Exception.Message }
    $sw.Stop()

    if ($err) {
        if ($Spec) { $status = 'SPEC' }
        elseif ($KnownBug) { $status = 'XFAIL' }
        else { $status = 'FAIL' }
    } else {
        if ($Spec) { $status = 'XSPEC' }
        elseif ($KnownBug) { $status = 'XPASS' }
        else { $status = 'PASS' }
    }
    Add-Result $script:Suite $Name $status $sw.ElapsedMilliseconds $err
    $color = switch ($status) {
        'PASS'   { 'Green' }
        'FAIL'   { 'Red' }
        'XFAIL'  { 'Yellow' }
        'XPASS'  { 'Magenta' }
        'SPEC'   { 'DarkYellow' }
        'XSPEC'  { 'Magenta' }
    }
    Write-Host ("  [{0,-5}] {1}" -f $status, $Name) -ForegroundColor $color
    if ($err -and $status -in 'FAIL', 'XPASS') {
        Write-Host ("          {0}" -f $err) -ForegroundColor DarkGray
    }
}

function Assert-True { param($Condition, [string]$Message) if (-not $Condition) { throw "Assert-True: $Message" } }
function Assert-False { param($Condition, [string]$Message) if ($Condition) { throw "Assert-False: $Message" } }
function Assert-Equal {
    param($Expected, $Actual, [string]$Message)
    if ($Expected -ne $Actual) {
        throw ("Assert-Equal: {0}`n            expected: {1}`n            actual  : {2}" -f $Message, $Expected, $Actual)
    }
}
function Assert-Match {
    param([string]$Pattern, [string]$Text, [string]$Message)
    if ($Text -notmatch $Pattern) { throw "Assert-Match: $Message (pattern '$Pattern' not found)" }
}
function Assert-NotMatch {
    param([string]$Pattern, [string]$Text, [string]$Message)
    if ($Text -match $Pattern) { throw "Assert-NotMatch: $Message (pattern '$Pattern' found)" }
}
function Assert-Throws {
    param([scriptblock]$Block, [string]$Pattern, [string]$Message)
    $threw = $false
    $msg = ''
    try { & $Block | Out-Null } catch { $threw = $true; $msg = $_.Exception.Message }
    if (-not $threw) { throw "Assert-Throws: expected a throw for $Message" }
    if ($Pattern -and ($msg -notmatch $Pattern)) { throw "Assert-Throws: message '$msg' did not match '$Pattern' for $Message" }
}

function Test-Elevated {
    try {
        $id = [Security.Principal.WindowsIdentity]::GetCurrent()
        $p = New-Object Security.Principal.WindowsPrincipal($id)
        return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { return $false }
}

function Reset-ClipGlobals {
    $global:ClipState = @{}
    $global:ClipSavedOutputs = @{}
    $global:ClipPendingConfirm = $null
    $global:ClipChatboxMaxLength = 0
}

# ---------------------------------------------------------------------------
# Payload extraction
# ---------------------------------------------------------------------------
function Get-PayloadText {
    param([string]$Path)
    $full = (Resolve-Path -LiteralPath $Path).Path
    $text = [IO.File]::ReadAllText($full)
    $fence = $text.IndexOf('```powershell')
    if ($fence -lt 0) { throw "No ```powershell fence in $full" }
    $start = $text.IndexOf("`n", $fence) + 1
    $end = $text.IndexOf("`n" + '```', $start)
    if ($end -lt 0) { throw "No closing fence in $full" }
    return $text.Substring($start, $end - $start)
}

function Get-PayloadBody {
    param([string]$Path)
    $code = Get-PayloadText -Path $Path
    # Cut the infinite listener; keep every definition and initializer.
    $cut = $code.IndexOf('Write-ClipStatus "`n[ClipMCP')
    if ($cut -gt 0) { return $code.Substring(0, $cut) }
    $cut = $code.IndexOf('Write-Host "`n[ClipMCP] Listening')
    if ($cut -gt 0) { return $code.Substring(0, $cut) }
    $cut = $code.IndexOf('while ($true) {')
    if ($cut -gt 0) { return $code.Substring(0, $cut) }
    throw 'Listener loop not found in payload'
}

# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------
function New-FixtureText {
    param([string]$Name, [string]$Text, [string]$Enc = 'utf8')
    $p = Join-Path $script:Root $Name
    switch ($Enc) {
        'utf8'    { [IO.File]::WriteAllText($p, $Text, (New-Object System.Text.UTF8Encoding($false))) }
        'utf8bom' { [IO.File]::WriteAllText($p, $Text, (New-Object System.Text.UTF8Encoding($true))) }
        'utf16'   { [IO.File]::WriteAllText($p, $Text, [System.Text.Encoding]::Unicode) }
        'cp1252'  { [IO.File]::WriteAllBytes($p, ([System.Text.Encoding]::GetEncoding(1252)).GetBytes($Text)) }
        default   { throw "Unknown encoding '$Enc'" }
    }
    return $p
}

function Get-FirstBytes {
    param([string]$Path, [int]$Count = 4)
    $b = [IO.File]::ReadAllBytes($Path)
    $take = [Math]::Min($Count, $b.Length)
    $out = @()
    for ($i = 0; $i -lt $take; $i++) { $out += ('{0:X2}' -f $b[$i]) }
    return ($out -join ' ')
}

function ConvertTo-B64([string]$Text) {
    return [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($Text))
}

# ---------------------------------------------------------------------------
# Markdown link checks (keeps the prose honest as files move)
# ---------------------------------------------------------------------------
function Get-MarkdownLocalLinks {
    param([string]$Path)
    $full = [IO.Path]::GetFullPath($Path)
    $dir = Split-Path -Parent $full
    $inFence = $false
    $prose = New-Object System.Collections.Generic.List[string]
    foreach ($line in [IO.File]::ReadAllLines($full)) {
        if ($line -match '^\s*```') { $inFence = -not $inFence; continue }
        if (-not $inFence) { $prose.Add($line) }
    }
    $text = ($prose -join "`n")
    # Inline code is documentation, not a link target.
    $text = [regex]::Replace($text, '`[^`]*`', '')
    $out = @()
    foreach ($m in [regex]::Matches($text, '\[[^\]]*\]\(\s*(<[^>]+>|[^)\s]+)(?:\s+["''][^"'']*["''])?\s*\)')) {
        $target = $m.Groups[1].Value
        if ($target.StartsWith('<') -and $target.EndsWith('>')) {
            $target = $target.Substring(1, $target.Length - 2)
        }
        if ($target -match '^(?i)(https?|mailto|tel|ftp):') { continue }
        if ($target.StartsWith('#')) {
            $file = $full
            $anchor = $target.Substring(1)
        } else {
            $parts = $target -split '#', 2
            $rel = [Uri]::UnescapeDataString($parts[0])
            $anchor = if ($parts.Count -gt 1) { $parts[1] } else { '' }
            $file = if ([IO.Path]::IsPathRooted($rel)) { [IO.Path]::GetFullPath($rel) }
                    else { [IO.Path]::GetFullPath((Join-Path $dir $rel)) }
        }
        $out += [pscustomobject]@{ Source = $full; Target = $target; File = $file; Anchor = $anchor }
    }
    return $out
}

function Get-MarkdownHeadingSlugs {
    param([string]$Path)
    $slugs = @{}
    $inFence = $false
    foreach ($line in [IO.File]::ReadAllLines($Path)) {
        if ($line -match '^\s*```') { $inFence = -not $inFence; continue }
        if ($inFence) { continue }
        if ($line -match '^\s{0,3}#{1,6}\s+(.+?)\s*$') {
            $h = $Matches[1] -replace '\s+#+\s*$', ''
            $h = $h -replace '`', ''
            $h = [regex]::Replace($h, '\[([^\]]*)\]\([^)]*\)', '$1')
            $h = $h.ToLowerInvariant()
            $h = [regex]::Replace($h, '[^\p{L}\p{Nd}\s_-]', '')
            $h = [regex]::Replace($h, '\s+', '-')
            $slugs[$h] = $true
        }
    }
    return $slugs
}

# ---------------------------------------------------------------------------
# Load the payload
# ---------------------------------------------------------------------------
Write-Host "Payload: $((Resolve-Path -LiteralPath $PayloadPath).Path)" -ForegroundColor DarkCyan
$payloadText = $null
try {
    $payloadText = Get-PayloadText -Path $PayloadPath
    $payloadBody = Get-PayloadBody -Path $PayloadPath
    . ([scriptblock]::Create($payloadBody))
} catch {
    Write-Host "FATAL: could not load payload: $($_.Exception.Message)" -ForegroundColor Red
    if (Test-Path $script:Root) { Remove-Item $script:Root -Recurse -Force -ErrorAction SilentlyContinue }
    exit 2
}

$script:Cp1252 = try { [System.Text.Encoding]::GetEncoding(1252) } catch { $null }

try {

# ===========================================================================
Describe 'Payload integrity'
# ===========================================================================
It 'Phase-1 block is present and plausibly large' {
    Assert-True ($payloadText.Length -gt 20000) "block is only $($payloadText.Length) chars"
}
It 'Payload parses and defines the documented functions' {
    $expected = @(
        'Get-ClipText', 'Set-ClipText', 'Test-ClipClipboard', 'Get-ClipHelp', 'Get-StringHash',
        'Request-ClipConfirm', 'Assert-ClipConfirm', 'Set-ClipVar', 'Get-ClipVar', 'Get-ClipState',
        'Clear-ClipState', 'Save-ClipOutput', 'Get-ClipSaved', 'Clear-ClipSaved',
        'Set-ClipChatboxMaxLength', 'Get-ClipChatboxMaxLength', 'New-ClipResponse',
        'Get-ClipSystemInfo', 'Get-ClipOfflineWindows', 'Get-ClipDiskInfo', 'Get-ClipNetworkInfo',
        'Get-ClipServiceInfo', 'Get-ClipProcessInfo', 'Get-ClipEventLog',
        'Get-ClipFileInfo', 'Read-ClipFile', 'Write-ClipFile', 'Patch-ClipFile',
        'Get-ClipRegistry', 'Set-ClipRegistry', 'Remove-ClipRegistry',
        'Repair-ClipBoot', 'Invoke-ClipHealth'
    )
    $missing = @($expected | Where-Object { -not (Get-Command $_ -ErrorAction SilentlyContinue) })
    Assert-Equal 0 $missing.Count ("missing: " + ($missing -join ', '))
}
It 'Every command advertised by Get-ClipHelp actually exists' {
    $help = (Get-ClipHelp | Out-String)
    $names = [regex]::Matches($help, '[A-Z][A-Za-z]+-Clip[A-Za-z]+') | ForEach-Object { $_.Value } | Sort-Object -Unique
    $missing = @($names | Where-Object { -not (Get-Command $_ -ErrorAction SilentlyContinue) })
    Assert-True ($names.Count -gt 20) "help only advertised $($names.Count) commands"
    Assert-Equal 0 $missing.Count ("advertised but missing: " + ($missing -join ', '))
}
It 'Sentinel and budget constants are initialised' {
    Assert-Equal '<<<HBCD_CMD_START>>>' $StartTag 'start tag'
    Assert-Equal '<<<HBCD_CMD_END>>>' $EndTag 'end tag'
    Assert-Equal 24000 $MaxOutputChars 'output budget'
}
It 'Test-ClipClipboard reports platform and backend' {
    $out = Test-ClipClipboard | Out-String
    Assert-Match 'STATUS: OK \| PLATFORM: (Windows|Linux|macOS) \| BACKEND: ' $out 'status line'
}

# ===========================================================================
Describe 'Documentation links'
# ===========================================================================
It 'README links the smoke test, weakness report, and receipts' {
    $readme = (Resolve-Path -LiteralPath $PayloadPath).Path
    $root = Split-Path -Parent $readme
    $raw = [IO.File]::ReadAllText($readme)
    foreach ($rel in @('tests/SMOKE-TEST.md', 'KNOWN-LLM-CODING-WEAKNESSES.md', 'tests/receipts/v0.2.0-test-runs.txt')) {
        Assert-True (Test-Path -LiteralPath (Join-Path $root ($rel -replace '/', '\'))) "missing $rel"
        Assert-Match ([regex]::Escape($rel)) $raw "README does not link $rel"
    }
}
It 'Every local markdown link points at an existing file and heading' {
    $readme = (Resolve-Path -LiteralPath $PayloadPath).Path
    $root = Split-Path -Parent $readme
    $docs = @(
        $readme,
        (Join-Path $root 'tests\SMOKE-TEST.md'),
        (Join-Path $root 'KNOWN-LLM-CODING-WEAKNESSES.md')
    )
    $bad = @()
    $count = 0
    foreach ($doc in $docs) {
        foreach ($link in @(Get-MarkdownLocalLinks -Path $doc)) {
            $count++
            if (-not (Test-Path -LiteralPath $link.File)) {
                $bad += "$([IO.Path]::GetFileName($doc)) -> $($link.Target) (file missing)"
                continue
            }
            if ($link.Anchor -and ($link.File -match '\.md$')) {
                $slugs = Get-MarkdownHeadingSlugs -Path $link.File
                if (-not $slugs.ContainsKey($link.Anchor.ToLowerInvariant())) {
                    $bad += "$([IO.Path]::GetFileName($doc)) -> $($link.Target) (heading missing)"
                }
            }
        }
    }
    Assert-True ($count -ge 3) "only $count local link(s) checked"
    Assert-Equal 0 $bad.Count ("broken links: " + ($bad -join '; '))
}

# ===========================================================================
Describe 'Hashing'
# ===========================================================================
It 'SHA-256 of "abc" is the known vector' {
    Assert-Equal 'BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD' (Get-StringHash 'abc') 'abc'
}
It 'SHA-256 of the empty string is the known vector' {
    Assert-Equal 'E3B0C44298FC1C149AFBF4C8996FB92427AE41E4649B934CA495991B7852B855' (Get-StringHash '') 'empty'
}
It 'Hash output is 64 uppercase hex characters' {
    Assert-Match '^[0-9A-F]{64}$' (Get-StringHash 'hello') 'shape'
}
It 'Different input produces a different hash' {
    Assert-True ((Get-StringHash 'a') -ne (Get-StringHash 'b')) 'collision on one-char input'
}

# ===========================================================================
Describe 'Transport (listener mirror, guarded)'
# ===========================================================================
# These assert the listener's documented framing rule. The guard below fails
# loudly if README.md changes that rule without this mirror being updated.
function Get-TransportState {
    param([string]$Text)
    $t = if ($null -eq $Text) { '' } else { $Text.Trim() }
    if ($t.StartsWith($StartTag) -and $t.EndsWith($EndTag)) { return 'Complete' }
    if ($t.StartsWith($StartTag)) { return 'Incomplete' }
    return 'NotAPacket'
}

It 'Listener source still matches the packet protocol' {
    $src = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $PayloadPath).Path)
    Assert-Match 'Test-ClipPacket -Text \$clip' $src 'packet parser call'
    Assert-Match 'Status -eq ''Incomplete''' $src 'incomplete-packet branch'
    Assert-Match 'scriptblock\]::Create' $src 'pre-execution parse'
    Assert-Match 'Format-ClipOutput' $src 'output truncation helper'
    Assert-Match 'New-ClipResponse' $src 'single response assembler'
    Assert-Match 'CHATBOX_MAX' $src 'chatbox limit advertised in the header'
    Assert-Match '\$LastHash' $src 'hash dedup'
}
It 'A CRLF packet is complete' {
    $clip = $StartTag + "`r`nWrite-Output hi`r`n" + $EndTag + "`r`n"
    Assert-Equal 'Complete' (Get-TransportState $clip) 'CRLF'
}
It 'An LF packet is complete' {
    $clip = $StartTag + "`nWrite-Output hi`n" + $EndTag
    Assert-Equal 'Complete' (Get-TransportState $clip) 'LF'
}
It 'Surrounding whitespace is tolerated' {
    $clip = "`r`n`r`n  " + $StartTag + "`r`nWrite-Output hi`r`n" + $EndTag + "`r`n`r`n"
    Assert-Equal 'Complete' (Get-TransportState $clip) 'padding'
}
It 'A missing end tag is detected as incomplete' {
    $clip = $StartTag + "`r`nWrite-Output hi"
    Assert-Equal 'Incomplete' (Get-TransportState $clip) 'truncated'
}
It 'Unrelated clipboard text is not a packet' {
    Assert-Equal 'NotAPacket' (Get-TransportState 'hello world') 'prose'
    Assert-Equal 'NotAPacket' (Get-TransportState '') 'empty'
}
It 'Dedup skips a repeated hash and accepts a changed one' {
    $last = Get-StringHash 'same'
    Assert-True ((Get-StringHash 'same') -eq $last) 'same hash'
    Assert-True ((Get-StringHash 'other') -ne $last) 'changed hash'
}

# ---- packet completeness protocol -------------------------------------------
It 'Test-ClipPacket reports Complete for a well-formed packet' {
    $clip = $StartTag + "`nWrite-Output hi`n" + $EndTag
    $r = Test-ClipPacket -Text $clip
    Assert-Equal 'Complete' $r.Status 'status'
    Assert-Equal 'Write-Output hi' $r.Body 'body'
    Assert-Equal 1 $r.Lines 'line count'
}
It 'Test-ClipPacket reports Incomplete for a missing end tag' {
    $r = Test-ClipPacket -Text ($StartTag + "`nWrite-Output hi")
    Assert-Equal 'Incomplete' $r.Status 'truncated packet'
}
It 'Test-ClipPacket reports NotAPacket for prose and empty clipboard' {
    Assert-Equal 'NotAPacket' (Test-ClipPacket -Text 'hello world').Status 'prose'
    Assert-Equal 'NotAPacket' (Test-ClipPacket -Text '').Status 'empty'
}
It 'A LINES=NN header is enforced before execution' {
    $good = $StartTag + "`nLINES=1`n---`nWrite-Output hi`n" + $EndTag
    Assert-Equal 'Complete' (Test-ClipPacket -Text $good).Status 'matching count'
    $bad = $StartTag + "`nLINES=5`n---`nWrite-Output hi`n" + $EndTag
    $r = Test-ClipPacket -Text $bad
    Assert-Equal 'Incomplete' $r.Status 'count mismatch'
    Assert-Match 'LINES=5' $r.Error 'reason names the header'
}
It 'Tolerates an indented header block' {
    $clip = $StartTag + "`n   LINES=1`n   ---`n   Write-Output hi`n" + $EndTag
    $r = Test-ClipPacket -Text $clip
    Assert-Equal 'Complete' $r.Status 'indented header rejected'
    Assert-Equal 1 $r.LinesExpected 'header not parsed'
    Assert-Equal 1 $r.Lines 'line count'
}
It 'A SHA256 header is verified when present' {
    $h = Get-StringHash 'Write-Output hi'
    $ok = $StartTag + "`nLINES=1`nSHA256=$h`n---`nWrite-Output hi`n" + $EndTag
    Assert-Equal 'Complete' (Test-ClipPacket -Text $ok).Status 'matching hash'
    $bad = $StartTag + "`nLINES=1`nSHA256=DEADBEEF`n---`nWrite-Output hi`n" + $EndTag
    Assert-Equal 'Incomplete' (Test-ClipPacket -Text $bad).Status 'bad hash'
}
It 'An incomplete packet is refused with a visible warning' {
    $src = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $PayloadPath).Path)
    Assert-Match 'Incomplete packet' $src 'no visible warning text'
    Assert-Match "if \(\`$pkt\.Status -eq 'Incomplete'\)" $src 'no refusal branch'
}
It 'The body is parse-validated before Invoke-Expression' {
    $bad = $StartTag + "`nif (1 {`n" + $EndTag
    $r = Test-ClipPacket -Text $bad
    Assert-Equal 'Incomplete' $r.Status 'unparseable body accepted'
    Assert-Match 'Parse error' $r.Error 'no parse diagnostic'
}
It 'Write-ClipStatus -Quiet writes nothing to the host' {
    $global:ClipStatusQuiet = $false
    $out = (Write-ClipStatus 'quiet-check' -Quiet -NoTitle 6>&1 | Out-String)
    Assert-Equal '' $out.Trim() 'quiet status leaked to host'
}
It 'Restore-ClipLast re-copies the last response' {
    $saved = $global:ClipBackend
    try {
        $global:ClipBackend = 'Missing'   # Set-ClipText becomes a no-op
        $global:ClipLastResponse = 'restore-me'
        $out = (Restore-ClipLast 6>&1 | Out-String)
        Assert-Match 'last output' $out 'no restore notice'
        Assert-Match 'restore-me' $global:ClipLastResponse 'last response lost'
        $out2 = (Restore-ClipLast -Packet 6>&1 | Out-String)
        Assert-Match 'nothing captured' $out2 'empty packet not reported'
    } finally { $global:ClipBackend = $saved }
}

# ===========================================================================
Describe 'Read-ClipFile'
# ===========================================================================
It 'Reads an exact line range and reports 1-based numbers' {
    $p = New-FixtureText 'ten.txt' ((1..10 | ForEach-Object { "L$_" }) -join "`r`n")
    $out = (Read-ClipFile -Path $p -StartLine 1 -Count 3 *>&1 | Out-String)
    Assert-Match 'LINES: 1\.\.3 of 10' $out 'header'
    Assert-Match '(?m)^\s+1: L1' $out 'line 1'
    Assert-Match '(?m)^\s+3: L3' $out 'line 3'
    Assert-NotMatch '(?m)^\s+4: L4' $out 'leaked line 4'
}
It 'Clamps a range that runs past the end' {
    $p = New-FixtureText 'ten2.txt' ((1..10 | ForEach-Object { "L$_" }) -join "`r`n")
    $out = (Read-ClipFile -Path $p -StartLine 5 -Count 200 *>&1 | Out-String)
    Assert-Match 'LINES: 5\.\.10 of 10' $out 'clamped header'
    Assert-Match '(?m)^\s+10: L10' $out 'last line'
}
It 'Clamps StartLine 0 to line 1' {
    $p = New-FixtureText 'ten3.txt' "a`r`nb`r`n"
    $out = (Read-ClipFile -Path $p -StartLine 0 -Count 1 *>&1 | Out-String)
    Assert-Match 'LINES: 1\.\.1 of 2' $out 'clamped start'
}
It 'Reads UTF-16 and UTF-8-BOM correctly' {
    $e = 'caf' + [char]0x00E9
    $p1 = New-FixtureText 'u16.txt' $e 'utf16'
    $p2 = New-FixtureText 'u8b.txt' $e 'utf8bom'
    Assert-Match ([regex]::Escape($e)) ((Read-ClipFile -Path $p1 -Count 5 *>&1 | Out-String)) 'utf16'
    Assert-Match ([regex]::Escape($e)) ((Read-ClipFile -Path $p2 -Count 5 *>&1 | Out-String)) 'utf8bom'
}
It 'Reads an ANSI/cp1252 file without mojibake' {
    if (-not $script:Cp1252) { throw 'cp1252 unavailable' }
    $e = 'caf' + [char]0x00E9
    $p = New-FixtureText 'ansi.txt' $e 'cp1252'
    $out = (Read-ClipFile -Path $p -Count 5 *>&1 | Out-String)
    Assert-Match ([regex]::Escape($e)) $out 'cp1252 text was mangled'
}
It 'Detects binary content instead of rendering it as text' {
    $bytes = New-Object byte[] 64
    (New-Object Random 7).NextBytes($bytes)
    $p = Join-Path $script:Root 'blob.bin'
    [IO.File]::WriteAllBytes($p, $bytes)
    $out = (Read-ClipFile -Path $p -Count 5 *>&1 | Out-String)
    Assert-Match 'BINARY|use -AsBase64' $out 'binary not flagged'
}
It 'Reports a missing file as an error' {
    $out = (Read-ClipFile -Path (Join-Path $script:Root 'nope.txt') *>&1 | Out-String)
    Assert-Match 'File not found' $out 'missing-file message'
}
It 'Base64 reads honour offset, max bytes, and EOF' {
    $bytes = New-Object byte[] 40
    for ($i = 0; $i -lt 40; $i++) { $bytes[$i] = [byte]$i }
    $p = Join-Path $script:Root 'blob40.bin'
    [IO.File]::WriteAllBytes($p, $bytes)

    $out = (Read-ClipFile -Path $p -AsBase64 -Offset 0 -MaxBytes 16 *>&1 | Out-String)
    $lines = $out -split "`r?`n"
    $si = [Array]::IndexOf($lines, '--- BASE64 START ---')
    Assert-True ($si -ge 0) 'no base64 start marker'
    $chunk = [Convert]::FromBase64String($lines[$si + 1])
    Assert-Equal '00-01-02-03-04-05-06-07-08-09-0A-0B-0C-0D-0E-0F' ([BitConverter]::ToString($chunk)) 'first chunk'
    Assert-Match 'EOF: False' $out 'premature EOF'

    $out2 = (Read-ClipFile -Path $p -AsBase64 -Offset 32 -MaxBytes 16 *>&1 | Out-String)
    $lines2 = $out2 -split "`r?`n"
    $si2 = [Array]::IndexOf($lines2, '--- BASE64 START ---')
    $chunk2 = [Convert]::FromBase64String($lines2[$si2 + 1])
    Assert-Equal '20-21-22-23-24-25-26-27' ([BitConverter]::ToString($chunk2)) 'last chunk'
    Assert-Match 'EOF: True' $out2 'missing EOF'
}
It 'Base64 read of an empty file terminates cleanly' {
    $p = Join-Path $script:Root 'empty.bin'
    [IO.File]::WriteAllBytes($p, (New-Object byte[] 0))
    $out = (Read-ClipFile -Path $p -AsBase64 *>&1 | Out-String)
    Assert-Match 'EOF: True' $out 'empty file'
}

# ===========================================================================
Describe 'Get-ClipFileInfo'
# ===========================================================================
It 'Reports size, 16K chunk count, and the real SHA-256' {
    $p = New-FixtureText 'info.bin' ('x' * 20000)
    $out = (Get-ClipFileInfo -Path $p *>&1 | Out-String)
    $hash = (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash
    Assert-Match 'BYTES: 20000' $out 'bytes'
    Assert-Match 'BASE64_CHUNKS_16K: 2' $out 'chunks'
    Assert-Match ([regex]::Escape($hash)) $out 'hash'
}
It 'Lists a directory and its item count' {
    $d = Join-Path $script:Root 'dir1'
    New-Item -ItemType Directory -Path $d -Force | Out-Null
    1..3 | ForEach-Object { [IO.File]::WriteAllText((Join-Path $d "f$_.txt"), 'x') }
    $out = (Get-ClipFileInfo -Path $d *>&1 | Out-String)
    Assert-Match 'STATUS: OK \| DIR:' $out 'dir status'
    Assert-Match 'ITEMS: 3' $out 'item count'
}
It 'Reports a missing path' {
    $out = (Get-ClipFileInfo -Path (Join-Path $script:Root 'gone') *>&1 | Out-String)
    Assert-Match 'Not found' $out 'missing'
}

# ===========================================================================
Describe 'Write-ClipFile'
# ===========================================================================
It 'Writes decoded bytes and reports the new hash' {
    $p = Join-Path $script:Root 'write1.bin'
    $b64 = ConvertTo-B64 'hello'
    $out = (Write-ClipFile -Path $p -Base64Content $b64 *>&1 | Out-String)
    Assert-Equal 'hello' ([IO.File]::ReadAllText($p)) 'content'
    Assert-Match ([regex]::Escape((Get-FileHash $p -Algorithm SHA256).Hash)) $out 'hash'
}
It 'Creates missing parent directories' {
    $p = Join-Path $script:Root 'a\b\c\deep.txt'
    Write-ClipFile -Path $p -Base64Content (ConvertTo-B64 'deep') | Out-Null
    Assert-True (Test-Path $p) 'file not created'
}
It 'Backs up an existing file before overwriting' {
    $p = New-FixtureText 'over.txt' 'original'
    Write-ClipFile -Path $p -Base64Content (ConvertTo-B64 'replacement') | Out-Null
    $bak = @(Get-ChildItem -LiteralPath $script:Root -Filter 'over.txt.bak_*')
    Assert-Equal 1 $bak.Count 'backup count'
    Assert-Equal 'original' ([IO.File]::ReadAllText($bak[0].FullName)) 'backup content'
    Assert-Equal 'replacement' ([IO.File]::ReadAllText($p)) 'new content'
}
It 'Appends without truncating' {
    $p = New-FixtureText 'app.txt' 'A'
    Write-ClipFile -Path $p -Base64Content (ConvertTo-B64 'B') -Append | Out-Null
    Assert-Equal 'AB' ([IO.File]::ReadAllText($p)) 'appended content'
}
It 'Backs up before an append too' {
    $p = New-FixtureText 'app2.txt' 'A'
    Write-ClipFile -Path $p -Base64Content (ConvertTo-B64 'B') -Append | Out-Null
    $bak = @(Get-ChildItem -LiteralPath $script:Root -Filter 'app2.txt.bak_*')
    Assert-Equal 1 $bak.Count 'no backup for append'
}
It 'Rejects invalid base64' {
    Assert-Throws { Write-ClipFile -Path (Join-Path $script:Root 'bad.bin') -Base64Content 'not base64!' } 'base64|format' 'invalid b64'
}

# ===========================================================================
Describe 'Patch-ClipFile'
# ===========================================================================
It 'Replaces exactly one line' {
    $p = New-FixtureText 'p1.txt' "one`r`ntwo`r`nthree`r`n"
    Patch-ClipFile -Path $p -StartLine 2 -EndLine 2 -ReplacementBase64 (ConvertTo-B64 'TWO') -NoBackup | Out-Null
    Assert-Equal 'one|TWO|three' (([IO.File]::ReadAllLines($p)) -join '|') 'content'
}
It 'Replaces a multi-line range with one line' {
    $p = New-FixtureText 'p2.txt' "one`r`ntwo`r`nthree`r`nfour`r`n"
    Patch-ClipFile -Path $p -StartLine 2 -EndLine 3 -ReplacementBase64 (ConvertTo-B64 'MID') -NoBackup | Out-Null
    Assert-Equal 'one|MID|four' (([IO.File]::ReadAllLines($p)) -join '|') 'content'
}
It 'Deletes a range when the replacement is whitespace-only' {
    # A single space reaches the delete branch after .Trim(); the empty-string
    # case is covered by the next test.
    $p = New-FixtureText 'p3.txt' "one`r`ntwo`r`nthree`r`n"
    Patch-ClipFile -Path $p -StartLine 2 -EndLine 2 -ReplacementBase64 ' ' -NoBackup | Out-Null
    Assert-Equal 'one|three' (([IO.File]::ReadAllLines($p)) -join '|') 'content'
}
It 'Accepts an empty Base64 replacement to delete a range' {
    $p = New-FixtureText 'p3b.txt' "one`r`ntwo`r`nthree`r`n"
    Patch-ClipFile -Path $p -StartLine 2 -EndLine 2 -ReplacementBase64 '' -NoBackup | Out-Null
    Assert-Equal 'one|three' (([IO.File]::ReadAllLines($p)) -join '|') 'content'
}
It 'Refuses a stale ExpectedSha256 and leaves the file untouched' {
    $p = New-FixtureText 'p4.txt' "one`r`ntwo`r`n"
    $old = (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash
    [IO.File]::WriteAllText($p, "changed`r`n")
    $before = [IO.File]::ReadAllText($p)
    $out = (Patch-ClipFile -Path $p -StartLine 1 -EndLine 1 -ReplacementBase64 (ConvertTo-B64 'X') -ExpectedSha256 $old -NoBackup *>&1 | Out-String)
    Assert-Match 'SHA256 mismatch' $out 'mismatch message'
    Assert-Equal $before ([IO.File]::ReadAllText($p)) 'file changed anyway'
}
It 'Refuses an invalid line range' {
    $p = New-FixtureText 'p5.txt' "one`r`ntwo`r`n"
    $out = (Patch-ClipFile -Path $p -StartLine 2 -EndLine 9 -ReplacementBase64 (ConvertTo-B64 'X') -NoBackup *>&1 | Out-String)
    Assert-Match 'Invalid line range' $out 'range message'
}
It 'Preserves CRLF line endings' {
    $p = New-FixtureText 'p6.txt' "one`r`ntwo`r`n"
    Patch-ClipFile -Path $p -StartLine 1 -EndLine 1 -ReplacementBase64 (ConvertTo-B64 'ONE') -NoBackup | Out-Null
    Assert-Match "`r`n" ([IO.File]::ReadAllText($p)) 'CRLF lost'
}
It 'Preserves LF line endings' {
    $p = New-FixtureText 'p7.txt' "one`ntwo`n"
    Patch-ClipFile -Path $p -StartLine 1 -EndLine 1 -ReplacementBase64 (ConvertTo-B64 'ONE') -NoBackup | Out-Null
    $t = [IO.File]::ReadAllText($p)
    Assert-Match "`n" $t 'LF lost'
    Assert-NotMatch "`r" $t 'CR introduced'
}
It 'Preserves an absent trailing newline' {
    $p = New-FixtureText 'p8.txt' "one`r`ntwo"
    Patch-ClipFile -Path $p -StartLine 2 -EndLine 2 -ReplacementBase64 (ConvertTo-B64 'TWO') -NoBackup | Out-Null
    Assert-False ([IO.File]::ReadAllText($p).EndsWith("`n")) 'newline added'
}
It 'Creates a timestamped backup by default' {
    $p = New-FixtureText 'p9.txt' "one`r`n"
    Patch-ClipFile -Path $p -StartLine 1 -EndLine 1 -ReplacementBase64 (ConvertTo-B64 'ONE') | Out-Null
    $bak = @(Get-ChildItem -LiteralPath $script:Root -Filter 'p9.txt.bak_*')
    Assert-Equal 1 $bak.Count 'backup count'
    Assert-Equal "one`r`n" ([IO.File]::ReadAllText($bak[0].FullName)) 'backup content'
}
It 'Preserves a UTF-8 BOM' {
    $p = New-FixtureText 'p10.txt' "one`r`ntwo`r`n" 'utf8bom'
    Patch-ClipFile -Path $p -StartLine 1 -EndLine 1 -ReplacementBase64 (ConvertTo-B64 'ONE') -NoBackup | Out-Null
    Assert-Equal 'EF BB BF' (Get-FirstBytes $p 3) 'BOM stripped'
}
It 'Preserves UTF-16 encoding' {
    $p = New-FixtureText 'p11.txt' "one`r`ntwo`r`n" 'utf16'
    Patch-ClipFile -Path $p -StartLine 1 -EndLine 1 -ReplacementBase64 (ConvertTo-B64 'ONE') -NoBackup | Out-Null
    Assert-Equal 'FF FE' (Get-FirstBytes $p 2) 'UTF-16 converted'
}
It 'Does not add a blank line when the replacement ends in a newline' {
    $p = New-FixtureText 'p12.txt' "a`r`nb`r`nc`r`n"
    Patch-ClipFile -Path $p -StartLine 2 -EndLine 2 -ReplacementBase64 (ConvertTo-B64 "B`n") -NoBackup | Out-Null
    Assert-Equal 3 ([IO.File]::ReadAllLines($p)).Count 'blank line inserted'
}
It 'Reports a missing file' {
    $out = (Patch-ClipFile -Path (Join-Path $script:Root 'nope.txt') -StartLine 1 -EndLine 1 -ReplacementBase64 ' ' *>&1 | Out-String)
    Assert-Match 'File not found' $out 'missing'
}

# ===========================================================================
Describe 'Session state and saved output'
# ===========================================================================
It 'Set/Get/Clear a session variable' {
    Reset-ClipGlobals
    Set-ClipVar -Key 'TargetRoot' -Value '/mnt/win' | Out-Null
    Assert-Match 'TargetRoot = /mnt/win' ((Get-ClipVar -Key 'TargetRoot') | Out-String) 'get'
    Assert-Match 'STATE MISSING' ((Get-ClipVar -Key 'Absent') | Out-String) 'missing'
    Assert-Match 'VARS: 1' ((Get-ClipState) | Out-String) 'count'
    Assert-Match 'Cleared 1' ((Clear-ClipState) | Out-String) 'clear'
}
It 'Save-ClipOutput captures and pages output' {
    Reset-ClipGlobals
    Save-ClipOutput -Name 'nums' -ScriptBlock { 1..300 } | Out-Null
    $page = (Get-ClipSaved -Name 'nums' -StartLine 1 -Count 3 | Out-String)
    Assert-Match 'LINES: 1\.\.3 of 300' $page 'header'
    Assert-Match '1: 1' $page 'first'
    Assert-Match '3: 3' $page 'third'
}
It 'Save-ClipOutput caps at 5000 lines' {
    Reset-ClipGlobals
    $out = (Save-ClipOutput -Name 'big' -ScriptBlock { 1..6000 } | Out-String)
    Assert-Match 'LINES: 5001' $out 'cap'
}
It 'Get-ClipSaved clamps an out-of-range StartLine' {
    Reset-ClipGlobals
    Save-ClipOutput -Name 'nums' -ScriptBlock { 1..300 } | Out-Null
    $out = (Get-ClipSaved -Name 'nums' -StartLine 500 -Count 200 | Out-String)
    Assert-NotMatch '500\.\.300' $out 'inverted range header'
}
It 'Get-ClipSaved reports an unknown buffer' {
    Reset-ClipGlobals
    $out = (Get-ClipSaved -Name 'absent' *>&1 | Out-String)
    Assert-Match "No saved output named 'absent'" $out 'unknown buffer'
}

# ===========================================================================
Describe 'Destructive-action gate'
# ===========================================================================
It 'Request-ClipConfirm issues a 10-hex token and stages the action' {
    Reset-ClipGlobals
    $out = (Request-ClipConfirm -ActionId 'wipe_bcd' -Summary 'Rebuild BCD' | Out-String)
    Assert-Match 'CONFIRM_TOKEN: [0-9A-F]{10}' $out 'token'
    Assert-True ($null -ne $global:ClipPendingConfirm) 'not staged'
}
It 'Assert-ClipConfirm accepts the matching token and clears the stage' {
    Reset-ClipGlobals
    Request-ClipConfirm -ActionId 'x' -Summary 'y' | Out-Null
    $tok = $global:ClipPendingConfirm.Token
    Assert-Match 'STATUS: CONFIRMED' ((Assert-ClipConfirm -Token $tok) | Out-String) 'confirmed'
    Assert-True ($null -eq $global:ClipPendingConfirm) 'stage not cleared'
}
It 'Assert-ClipConfirm rejects a wrong token' {
    Reset-ClipGlobals
    Request-ClipConfirm -ActionId 'x' -Summary 'y' | Out-Null
    Assert-Throws { Assert-ClipConfirm -Token 'WRONG' } 'Invalid confirmation token' 'wrong token'
}
It 'A wrong token does not discard a valid staged action' {
    Reset-ClipGlobals
    Request-ClipConfirm -ActionId 'x' -Summary 'y' | Out-Null
    try { Assert-ClipConfirm -Token 'WRONG' | Out-Null } catch { }
    Assert-True ($null -ne $global:ClipPendingConfirm) 'stage burned by a typo'
}
It 'An expired token is rejected' {
    Reset-ClipGlobals
    Request-ClipConfirm -ActionId 'x' -Summary 'y' | Out-Null
    $tok = $global:ClipPendingConfirm.Token
    $global:ClipPendingConfirm.Created = (Get-Date).AddMinutes(-11)
    Assert-Throws { Assert-ClipConfirm -Token $tok } 'expired' 'expiry'
}
It 'Assert-ClipConfirm with nothing staged is rejected' {
    Reset-ClipGlobals
    Assert-Throws { Assert-ClipConfirm -Token 'X' } 'No destructive action' 'nothing staged'
}
It 'The gate can be satisfied inside one packet (documents the limitation)' {
    Reset-ClipGlobals
    $out = (& {
        $r = Request-ClipConfirm -ActionId 'x' -Summary 'y'
        $line = @($r | Where-Object { $_ -match 'CONFIRM_TOKEN: [0-9A-F]{10}' })[0]
        $tok = ($line -replace '.*CONFIRM_TOKEN: ', '').Trim()
        Assert-ClipConfirm -Token $tok
    } *>&1 | Out-String)
    Assert-Match 'STATUS: CONFIRMED' $out 'one block staged and confirmed'
}

# ===========================================================================
Describe 'Registry helpers'
# ===========================================================================
It 'Get-ClipRegistry reads HKCU:\Environment' {
    $out = (Get-ClipRegistry -Path 'HKCU:\Environment' -Depth 0 *>&1 | Out-String)
    Assert-Match 'STATUS: OK \| KEY:' $out 'read'
}
It 'Set-ClipRegistry -WhatIf does not write' {
    $key = 'HKCU:\Software\SneakerNet_WhatIf'
    $out = (Set-ClipRegistry -Path $key -Name 'X' -Value 1 -Type DWord -WhatIf *>&1 | Out-String)
    Assert-Match 'WHATIF' $out 'whatif'
    Assert-False (Test-Path $key) 'key was created'
}
It 'Remove-ClipRegistry -WhatIf does not delete' {
    $key = 'HKCU:\Software\SneakerNet_RemoveWhatIf'
    New-Item -Path $key -Force | Out-Null
    try {
        $out = (Remove-ClipRegistry -Path $key -WhatIf *>&1 | Out-String)
        Assert-Match 'WHATIF' $out 'whatif'
        Assert-True (Test-Path $key) 'key was deleted'
    } finally {
        Remove-Item -Path $key -Recurse -Force -ErrorAction SilentlyContinue
    }
}
It 'Get-ClipRegistry reports a missing key' {
    $out = (Get-ClipRegistry -Path 'HKCU:\Software\SneakerNet_DefinitelyAbsent' *>&1 | Out-String)
    Assert-Match 'Registry path not found' $out 'missing'
}
It 'Mount-ClipHive / Dismount-ClipHive support offline hives' {
    if (-not $global:IsWinOS) { throw 'Windows-only feature; suite expects Windows here' }
    $hive = Join-Path $script:Root 'SYSTEM'
    [IO.File]::WriteAllBytes($hive, (New-Object byte[] 4))
    $m = (Mount-ClipHive -Path $hive -WhatIf | Out-String)
    Assert-Match 'WHATIF: Would load hive' $m 'mount -WhatIf'
    $d = (Dismount-ClipHive -Key 'HKLM\SNEAKER_OFF' -WhatIf | Out-String)
    Assert-Match 'WHATIF: Would unload' $d 'dismount -WhatIf'
}
It 'Repair-ClipBoot accepts -Store for the offline BCD' {
    $cmd = Get-Command Repair-ClipBoot
    Assert-True ($cmd.Parameters.ContainsKey('Store')) 'no -Store parameter'
}
It 'Invoke-ClipHealth rejects an unknown mode' {
    Assert-Throws { Invoke-ClipHealth -Mode 'Bogus' } 'Bogus|ValidateSet' 'invalid mode'
}

# ===========================================================================
Describe 'Inventory (slow)' 
# ===========================================================================
It 'Get-ClipSystemInfo reports STATUS: OK' -Skip:(-not $IncludeSlow) {
    $out = (Get-ClipSystemInfo *>&1 | Out-String)
    Assert-Match 'STATUS: OK \| PLATFORM: (Windows|Linux)' $out 'status'
}
It 'Get-ClipSystemInfo does not leak an access-denied error' -Skip:((-not $IncludeSlow) -or (Test-Elevated)) {
    $out = (Get-ClipSystemInfo *>&1 | Out-String)
    Assert-NotMatch 'Access is denied' $out 'spurious access denied'
}
It 'Get-ClipDiskInfo reports a STATUS line' -Skip:(-not $IncludeSlow) {
    $out = (Get-ClipDiskInfo *>&1 | Out-String)
    Assert-Match 'STATUS: (OK|PARTIAL)' $out 'status'
}
It 'Get-ClipNetworkInfo reports adapters' -Skip:(-not $IncludeSlow) {
    $out = (Get-ClipNetworkInfo *>&1 | Out-String)
    Assert-Match 'STATUS: OK \| ACTIVE_ADAPTERS:' $out 'status'
}
It 'Get-ClipProcessInfo returns the top N' -Skip:(-not $IncludeSlow) {
    $out = (Get-ClipProcessInfo -Top 3 *>&1 | Out-String)
    Assert-Match 'STATUS: OK \| SHOWING_TOP:' $out 'status'
}
It 'Get-ClipServiceInfo matches a known service' -Skip:(-not $IncludeSlow) {
    $out = (Get-ClipServiceInfo -Name 'Winmgmt' *>&1 | Out-String)
    Assert-Match 'STATUS: OK \| SERVICES_MATCHED: [1-9]' $out 'status'
}
It 'Get-ClipEventLog returns events or a clean unavailable status' -Skip:(-not $IncludeSlow) {
    $out = (Get-ClipEventLog -LogName System -Newest 2 *>&1 | Out-String)
    Assert-Match 'STATUS: (OK|EMPTY_OR_UNAVAILABLE|UNAVAILABLE)' $out 'status'
}
It 'Get-ClipOfflineWindows reports a STATUS line' {
    $out = (Get-ClipOfflineWindows *>&1 | Out-String)
    Assert-Match 'STATUS: (OK|NONE_FOUND)' $out 'status'
}
It 'Get-ClipOfflineWindows finds the running Windows when elevated' -Skip:(-not (Test-Elevated)) {
    $out = (Get-ClipOfflineWindows *>&1 | Out-String)
    Assert-Match 'OS_CANDIDATE: C:\\Windows' $out 'running OS not found'
}
It 'Get-ClipOfflineWindows does not leak access-denied when not elevated' -Skip:(Test-Elevated) {
    $out = (Get-ClipOfflineWindows *>&1 | Out-String)
    Assert-NotMatch 'Access is denied' $out 'unhandled protected-hive probe'
}

# ===========================================================================
Describe 'Truncation budget'
# ===========================================================================
It 'A 30000-char output is cut to fit MaxOutputChars' {
    $s = 'A' * 30000
    $f = Format-ClipOutput -Text $s -Limit 24000
    Assert-True $f.Truncated 'output was not truncated'
    Assert-True ($f.Text.Length -le 24000) "truncated output is $($f.Text.Length) chars, budget 24000"
    Assert-Match 'TRUNCATED' $f.Text 'no truncation marker'
    Assert-True ($f.Omitted -gt 0) 'no omitted-char count'
}
It 'Truncation keeps both the head and the tail' {
    $s = ('A' * 15000) + 'MIDDLE' + ('B' * 15000)
    $f = Format-ClipOutput -Text $s -Limit 24000
    Assert-True ($f.Text.StartsWith('A')) 'head missing'
    Assert-True ($f.Text.EndsWith('B')) 'tail missing'
    Assert-False ($f.Text.Contains('MIDDLE')) 'middle not trimmed'
}

# ===========================================================================
Describe 'Chatbox sizing'
# ===========================================================================
It 'An undeclared chatbox leaves the normal output budget alone' {
    Reset-ClipGlobals
    Assert-Equal $MaxOutputChars (Get-ClipOutputLimit) 'default limit'
}
It 'A declared chatbox reserves room for the response envelope' {
    Reset-ClipGlobals
    $global:ClipChatboxMaxLength = 4000
    $limit = Get-ClipOutputLimit
    Assert-True ($limit -lt 4000) "limit $limit did not reserve header room"
    Assert-True ($limit -gt 0) "limit $limit must be positive"
    $global:ClipChatboxMaxLength = 0
}
It 'Set-ClipChatboxMaxLength sets and clears the ceiling' {
    Reset-ClipGlobals
    Set-ClipChatboxMaxLength -Chars 6000 | Out-Null
    Assert-Equal 6000 $global:ClipChatboxMaxLength 'set'
    Assert-Match 'CHATBOX_MAX: 6000' (Get-ClipChatboxMaxLength | Out-String) 'get'
    Set-ClipChatboxMaxLength -Chars 0 | Out-Null
    Assert-Equal 0 $global:ClipChatboxMaxLength 'cleared'
}
It 'A response advertises the chatbox limit and fits inside it' {
    Reset-ClipGlobals
    $global:ClipChatboxMaxLength = 2000
    try {
        $resp = New-ClipResponse -PacketHash 'ABCDEF12' -Lines 1 -Output ('X' * 30000) -ErrorCount 0 -NativeExit '0' -DurationMs 1
        Assert-Match 'CHATBOX_MAX: 2000' $resp.Text 'header names the limit'
        Assert-Match 'OUTPUT_LIMIT: \d+' $resp.Text 'header names the body budget'
        Assert-True ($resp.Text.Length -le 2000) "response is $($resp.Text.Length) chars, limit 2000"
        Assert-True $resp.Truncated 'body was not truncated'
        Assert-Match 'TRUNCATED: True' $resp.Text 'header did not flag truncation'
    } finally {
        $global:ClipChatboxMaxLength = 0
    }
}
It 'An undeclared chatbox reports zero without truncating small output' {
    Reset-ClipGlobals
    $resp = New-ClipResponse -PacketHash 'ABCDEF12' -Lines 1 -Output 'hello' -NativeExit '0'
    Assert-Match 'CHATBOX_MAX: 0' $resp.Text 'unset limit should be visible'
    Assert-False $resp.Truncated 'small output was truncated'
    Assert-True ($resp.Text.Contains('hello')) 'body missing'
}

# ===========================================================================
Describe 'Listener integration (opt-in)'
# ===========================================================================
It 'Executes one complete packet and ignores the self-echo' -Skip:(-not $IncludeIntegration) {
    $packetFile = Join-Path $script:Root 'packet.txt'
    $lastFile   = Join-Path $script:Root 'last.txt'
    $logFile    = Join-Path $script:Root 'log.txt'
    $packet = $StartTag + "`r`nWrite-Output 'integration-ok'`r`n" + $EndTag
    [IO.File]::WriteAllText($packetFile, $packet, (New-Object System.Text.UTF8Encoding($false)))
    $readme = (Resolve-Path -LiteralPath $PayloadPath).Path

    $job = Start-Job -ScriptBlock {
        param($ReadmePath, $PacketPath, $LastFile, $LogFile)
        $readme = [IO.File]::ReadAllText($ReadmePath)
        $fence = $readme.IndexOf('```powershell')
        $start = $readme.IndexOf("`n", $fence) + 1
        $end = $readme.IndexOf("`n" + '```', $start)
        $code = $readme.Substring($start, $end - $start)
        $loopAt = $code.IndexOf('while ($true) {')
        . ([scriptblock]::Create($code.Substring(0, $loopAt)))
        $loop = $code.Substring($loopAt)
        $global:__sn_phase = 0
        function Get-ClipText {
            switch ($global:__sn_phase) {
                0 { $global:__sn_phase = 1; return [IO.File]::ReadAllText($PacketPath) }
                1 { $global:__sn_phase = 2; if (Test-Path $LastFile) { return [IO.File]::ReadAllText($LastFile) } return $null }
                default { return $null }
            }
        }
        function Set-ClipText([string]$Text) {
            [IO.File]::WriteAllText($LastFile, $Text)
            [IO.File]::AppendAllText($LogFile, '===PACKET===' + [Environment]::NewLine)
        }
        Invoke-Expression $loop
    } -ArgumentList $readme, $packetFile, $lastFile, $logFile

    try {
        $deadline = (Get-Date).AddSeconds(15)
        while ((Get-Date) -lt $deadline -and -not (Test-Path $logFile)) { Start-Sleep -Milliseconds 200 }
        Start-Sleep -Milliseconds 300
        Assert-True (Test-Path $logFile) 'listener produced no output'
        $last = [IO.File]::ReadAllText($lastFile)
        $log = [IO.File]::ReadAllText($logFile)
        Assert-Match '<<<HBCD_OUT_START>>>' $last 'output packet'
        Assert-Match 'integration-ok' $last 'command output'
        Assert-Match 'CHATBOX_MAX: 0 \| OUTPUT_LIMIT: 24000' $last 'response did not advertise the chatbox budget'
        Assert-Equal 1 ([regex]::Matches($log, '===PACKET===').Count) 'packet written more than once'
    } finally {
        Stop-Job $job -ErrorAction SilentlyContinue
        Remove-Job $job -Force -ErrorAction SilentlyContinue
    }
}

# ===========================================================================
Describe 'Clipboard round trip (opt-in)'
# ===========================================================================
It 'Set-ClipText then Get-ClipText returns the same text' -Skip:(-not $IncludeClipboard) {
    $orig = $null
    try { $orig = Get-Clipboard -Raw -ErrorAction SilentlyContinue } catch { }
    try {
        $marker = 'sneaker-net-test-' + [guid]::NewGuid().ToString('N')
        Set-ClipText -Text $marker
        Start-Sleep -Milliseconds 200
        Assert-Equal $marker (Get-ClipText) 'clipboard round trip'
    } finally {
        if ($null -ne $orig) { Set-Clipboard -Value $orig -ErrorAction SilentlyContinue }
    }
}

} finally {
    if (Test-Path $script:Root) { Remove-Item $script:Root -Recurse -Force -ErrorAction SilentlyContinue }
}

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
$count = @{}
foreach ($s in 'PASS', 'FAIL', 'XFAIL', 'XPASS', 'SPEC', 'XSPEC', 'SKIP') {
    $count[$s] = @($script:Results | Where-Object { $_.Status -eq $s }).Count
}

Write-Host ("`n{0} checks: PASS {1}  FAIL {2}  XFAIL {3}  XPASS {4}  SPEC {5}  XSPEC {6}  SKIP {7}" -f `
    $script:Results.Count, $count['PASS'], $count['FAIL'], $count['XFAIL'], $count['XPASS'], $count['SPEC'], $count['XSPEC'], $count['SKIP']) `
    -ForegroundColor White

$bugs = @($script:Results | Where-Object { $_.Status -in 'XFAIL', 'SPEC' })
if ($bugs.Count -gt 0) {
    Write-Host "`nOpen defects / missing features (asserted as desired behaviour):" -ForegroundColor Yellow
    foreach ($b in $bugs) {
        Write-Host ("  [{0}] {1}" -f $b.Status, $b.Name) -ForegroundColor Yellow
        if ($b.Detail) { Write-Host ("        {0}" -f $b.Detail) -ForegroundColor DarkGray }
    }
}
$fixed = @($script:Results | Where-Object { $_.Status -in 'XPASS', 'XSPEC' })
if ($fixed.Count -gt 0) {
    Write-Host "`nResolved - remove the -KnownBug / -Spec marker:" -ForegroundColor Magenta
    foreach ($f in $fixed) { Write-Host ("  [{0}] {1}" -f $f.Status, $f.Name) -ForegroundColor Magenta }
}

$fail = $count['FAIL']
$strictFail = $fail + $count['XFAIL'] + $count['SPEC'] + $count['XPASS'] + $count['XSPEC']
if ($StrictSpec) { exit ([int]($strictFail -gt 0)) }
exit ([int]($fail -gt 0))
