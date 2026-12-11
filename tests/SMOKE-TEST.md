# Manual Smoke Test — Windows / WinPE

**Purpose:** validate the things the automated suite cannot: the real clipboard backend, the console/beep/title UX, and one live end-to-end packet on the target machine.

**Safety:** Parts 0–2 are non-destructive. Part 3 (offline hive / BCD) is optional and read-only until you deliberately run the mount/backup commands. Nothing here formats, wipes, or edits a boot entry.

**What you need**

- The target running Windows or Hiren's WinPE **with a desktop session**.
- `README.md` and `tests\run-tests.ps1`, copied together (keep the `tests\` subfolder).
- An elevated PowerShell: `powershell.exe` 5.1+ or `pwsh` 7+.

Record results in the table at the end. If something fails, capture the notes in **Failure capture**.

---

## Part 0 — Run the zero-dependency suite on the target

From the folder that contains `README.md`:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-tests.ps1
```

If the files are not in the usual layout, point at the README explicitly:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-tests.ps1 -PayloadPath .\README.md
```

**Expected on a normal Windows host:** `FAIL 0`, `XFAIL 0`, `XPASS 0`, `SPEC 0`, `XSPEC 0`. `SKIP` counts vary with elevation and optional flags. Record the summary line.

> If the suite cannot load the payload, stop and fix the layout; the rest of this test assumes the same `README.md`.

---

## Part 1 — Start the bridge and gate the clipboard

1. Copy the **Phase 1 payload** from `README.md` into the elevated window and press Enter.
   - Expect: `[ClipMCP 0.2.0] Listening on Windows clipboard ...`
   - Expect: the console title changes to `ClipMCP 0.2.0 | ...`

2. Copy this packet (use the code block's Copy button) and wait for the bell:

```powershell
<<<HBCD_CMD_START>>>
LINES=2
---
Test-ClipClipboard
Get-Command Get-Clipboard, Set-Clipboard | Select-Object -ExpandProperty Name
<<<HBCD_CMD_END>>>
```

   - Expect the output block on the clipboard, with:
     - `STATUS: OK | PLATFORM: Windows | BACKEND: Windows`
     - `Get-Clipboard` and `Set-Clipboard` both listed.

**Gate 0:** if `BACKEND: Missing`, or either cmdlet is absent, or `Set-ClipText` / `Get-ClipText` fails, **stop**. This WinPE build cannot use the clipboard bridge as written. Record the error. A future fallback would be `System.Windows.Forms.Clipboard`, which v0.2.0 does not implement.

3. Optional clipboard round trip in the console:

```powershell
Set-ClipText "smoke-123"; Get-ClipText
```

   - Expect `smoke-123`. Paste into Notepad to confirm the OS clipboard really holds it.

---

## Part 2 — Protocol and UX checks

For each packet: copy it, wait for the bell, read the console, then paste the `<<<HBCD_OUT_START>>>` block into a scratch file. Mark **PASS/FAIL**.

### T1 — Complete packet executes (`LINES` matches)

```powershell
<<<HBCD_CMD_START>>>
LINES=4
---
Remove-Item "$env:TEMP\sneaker-smoke-bad.txt" -ErrorAction SilentlyContinue
Set-Content "$env:TEMP\sneaker-smoke-ok.txt" "ran"
Write-Output "SMOKE-OK"
Get-Date -Format o
<<<HBCD_CMD_END>>>
```

Expect:

- Console: `[1/3] Packet ... | 4 lines ...`, `[2/3] Running since ...`, `[3/3] ... copied`
- One high beep
- Clipboard header: `ERRORS: 0`, `TRUNCATED: False`, `NATIVE_EXIT_CODE: 0`
- Body contains `SMOKE-OK` and an ISO timestamp
- `Test-Path "$env:TEMP\sneaker-smoke-ok.txt"` → `True`

### T2 — `LINES` mismatch is refused

```powershell
<<<HBCD_CMD_START>>>
LINES=9
---
Set-Content "$env:TEMP\sneaker-smoke-bad.txt" "ran"
Write-Output "SHOULD-NOT-RUN"
<<<HBCD_CMD_END>>>
```

Expect:

- Console: `[Incomplete packet] Incomplete packet: LINES=9 but the body has 2 line(s). NOT executed.`
- Three short beeps
- Clipboard unchanged (no `<<<HBCD_OUT_START>>>`)
- `Test-Path "$env:TEMP\sneaker-smoke-bad.txt"` → `False`
- Wait ~2 seconds: the warning must **not** repeat for the same clipboard text.

### T3 — Missing end sentinel is refused

```powershell
<<<HBCD_CMD_START>>>
Set-Content "$env:TEMP\sneaker-smoke-bad.txt" "ran"
```

Expect: `[Incomplete packet] ... end sentinel missing ...`, three short beeps, no output, `sneaker-smoke-bad.txt` → `False`.

### T4 — Parse error is refused before execution

```powershell
<<<HBCD_CMD_START>>>
LINES=1
---
if (1 {
<<<HBCD_CMD_END>>>
```

Expect: `[Incomplete packet] Parse error: ...`, three short beeps, nothing executed. (The parser classifies an unparseable body as `Incomplete`; that is intentional.)

### T5 — Errors are visible, not reported as success

```powershell
<<<HBCD_CMD_START>>>
LINES=2
---
Write-Output "BEFORE-ERROR"
Write-Error "SMOKE-ERROR"
<<<HBCD_CMD_END>>>
```

Expect:

- `[3/3] ... ERRORS: 1` in red
- The first output lines echoed in dark red
- Two low beeps
- Clipboard header `ERRORS: 1`; body contains `BEFORE-ERROR` and `ERROR: SMOKE-ERROR`
- `NATIVE_EXIT_CODE` may still be `0`. `ERRORS` is the authoritative signal.

### T6 — `Restore-ClipLast`

1. After T5, copy unrelated text (for example `hello`).
2. In the console run `Restore-ClipLast`.
   - Expect `RESTORE: ... last output ...` and the T5 output block back on the clipboard.
3. Run `Restore-ClipLast -Packet` after T1.
   - Expect the last **complete** inbound packet to be restored.
4. Start a fresh listener and run `Restore-ClipLast` before any packet.
   - Expect `RESTORE: nothing captured yet in this session.`

### T7 — `STOP`

```powershell
<<<HBCD_CMD_START>>>
LINES=1
---
STOP
<<<HBCD_CMD_END>>>
```

Expect: `[2/3] STOP received. Listener exiting; ...`, one high beep, clipboard holds `STATUS: STOPPED`, and the prompt returns (the loop has exited).

### T8 — Truncation (optional, large output)

```powershell
<<<HBCD_CMD_START>>>
LINES=1
---
'X' * 30000
<<<HBCD_CMD_END>>>
```

Expect:

- `[3/3] ... TRUNCATED`
- Two-tone beep
- Clipboard header `TRUNCATED: True`
- Body is **≤ 24,000 characters**, contains `... [TRUNCATED ...] ...`, and keeps both the head and the tail (`X` at both ends)

### T9 — Transcript

After T1 and T5, run:

```powershell
Get-ClipTranscript -StartLine 1 -Count 40
```

Expect `TRANSCRIPT: <temp>\sneakernet\transcript.log | LINES: ...` with the commands and outputs. On a fresh listener with no runs yet, expect `STATUS: EMPTY | No transcript yet.`

### T10 — Chatbox limit (declared response budget)

The payload's 24,000-character budget is not the same as the chat UI's input limit. This check confirms the response is trimmed to the **declared** ceiling, header included.

1. In the console, declare a small ceiling:

```powershell
Set-ClipChatboxMaxLength -Chars 2000
```

   - Expect `CHATBOX: 2000 | OUTPUT_LIMIT: ...` (the body budget is lower because the header and sentinels must fit too).

2. Send the T8 large-output packet again.

   - Expect the clipboard header `CHATBOX_MAX: 2000` and `TRUNCATED: True`.
   - Expect the **entire** output block (sentinels and header included) to be ≤ 2,000 characters.
   - Paste it into the actual chat UI and confirm the model receives the whole block with no UI-side cut.

3. Clear the ceiling:

```powershell
Set-ClipChatboxMaxLength -Chars 0
```

   - Expect `CHATBOX: CLEARED ...`; the next response header says `CHATBOX_MAX: 0`.

If the UI still truncates below 2,000 characters, record the UI name and the largest block it accepted, then lower `-Chars` to that value.

---

## Part 3 — Optional offline checks (elevated, read-only first)

Only if there is a mounted offline Windows. Replace `D:` with the real drive.

| Command | Expected |
|---|---|
| `Mount-ClipHive -Path "D:\" -WhatIf` | `WHATIF: Would load hive 'D:\Windows\System32\config\SOFTWARE' at HKLM\SNEAKER_OFF` |
| `Dismount-ClipHive -WhatIf` | `WHATIF: Would unload HKLM\SNEAKER_OFF` |
| `Repair-ClipBoot -Action Status` | `STATUS: OK | WINPE: ... | STORE: (current system) | BOOT_TOOLS: ...` |
| `Repair-ClipBoot -Action Status -Store "D:\EFI\Microsoft\Boot\BCD"` | `STORE: D:\EFI...` plus read-only `bcdedit` enumeration |
| `Repair-ClipBoot -Action BcdBackup -Store "D:\EFI\Microsoft\Boot\BCD"` | `BCD exported to: ...`; verify the file exists in `%TEMP%` |

Only then, if you actually intend to inspect the offline registry:

```powershell
Mount-ClipHive -Path "D:\"
Get-ClipRegistry -Path "HKLM:\SNEAKER_OFF\Microsoft\Windows NT\CurrentVersion" -Depth 1
Dismount-ClipHive
```

Expect `STATUS: OK | LOADED: ...`, then a registry listing, then `STATUS: OK | UNLOADED: ...`.

---

## Results

| Check | PASS/FAIL | Notes |
|---|---|---|
| Part 0 suite |  | summary line: |
| Gate 0 clipboard backend |  |  |
| T1 complete packet |  |  |
| T2 `LINES` mismatch |  |  |
| T3 missing end sentinel |  |  |
| T4 parse error |  |  |
| T5 error visibility |  |  |
| T6 `Restore-ClipLast` |  |  |
| T7 `STOP` |  |  |
| T8 truncation |  |  |
| T9 transcript |  |  |
| T10 chatbox limit |  | largest block the UI accepted: |
| Part 3 offline (optional) |  |  |

---

## Failure capture

Record at least:

- `$PSVersionTable.PSVersion` / `PSEdition`, elevation, OS build, WinPE yes/no
- `Test-ClipClipboard` and `Get-Command Get-Clipboard, Set-Clipboard` output
- The exact console lines and the beep pattern you heard
- The clipboard header (or "clipboard empty / not read")
- Whether pasting into Notepad shows what `Set-ClipText` wrote
- For packet failures: the exact `[Incomplete packet]` reason and whether `sneaker-smoke-bad.txt` was created

---

## What this test settles

- Whether the Windows/WinPE clipboard backend actually exists and round-trips (Gate 0).
- Whether the listener's host-side UX (3-phase status, title, beeps, red error lines) behaves on a real console.
- Whether a real complete packet executes and a real incomplete packet is refused.
- Whether `Restore-ClipLast`, `STOP`, truncation, the transcript, and a declared chatbox ceiling work outside the mocked test loop.

It does **not** replace the automated suite; run both.
