# Known LLM Coding Weaknesses

**What this is.** A field guide to the failure patterns found while hardening `LLM_Sneaker_Net` v0.2.0. Most are tied to the black-box test that now guards them; two notes at the end record what tests cannot or do not prove. It is not a model ranking.

**Where it came from.** These defects were present in a payload that looked complete and had already survived at least one earlier model review. The point is not which model missed them. The point is that the code read plausibly, ran on the happy path, and still corrupted files, misreported success, or half-executed a paste. Black-box tests caught what review did not.

**How to use it.** When you ask an LLM to write systems code, do not ask "does this look right?" Ask the review questions in each section. Then run the test that encodes the answer.

**Receipts.** The suite is `tests/run-tests.ps1`; it extracts the payload from the first `powershell` fence in `README.md` and tests the real functions. The recorded runs are in [`tests/receipts/v0.2.0-test-runs.txt`](tests/receipts/v0.2.0-test-runs.txt). The manual checks that the suite cannot prove are in [`tests/SMOKE-TEST.md`](tests/SMOKE-TEST.md).

---

## Findings at a glance

| # | Weakness | Concrete defect it produced | Guarding test(s) |
|---|---|---|---|
| 1 | Default-encoding bias | ANSI/cp1252 text became mojibake; UTF-16 and UTF-8-BOM were misread | `Reads an ANSI/cp1252 file without mojibake`, `Reads UTF-16 and UTF-8-BOM correctly`, `Preserves a UTF-8 BOM`, `Preserves UTF-16 encoding` |
| 2 | Bytes treated as text | Binary blobs were rendered into the clipboard | `Detects binary content instead of rendering it as text` |
| 3 | Truthiness collapse | An empty `ReplacementBase64` could not express "delete this range" | `Accepts an empty Base64 replacement to delete a range` |
| 4 | Split/join asymmetry | A replacement ending in a newline inserted a blank line | `Does not add a blank line when the replacement ends in a newline` |
| 5 | Boundary arithmetic | An out-of-range `StartLine` could index past the end instead of clamping | `Get-ClipSaved clamps an out-of-range StartLine`; `Clamps a range that runs past the end`; `Clamps StartLine 0 to line 1` |
| 6 | State changed before validation | A wrong confirmation token consumed the valid staged action | `A wrong token does not discard a valid staged action` |
| 7 | Errors are data | A non-elevated drive scan leaked access-denied text into output | `Get-ClipOfflineWindows does not leak access-denied when not elevated` |
| 8 | Budget math counts the marker | A 30,000-char result could exceed the 24,000-char budget or lose its tail | `A 30000-char output is cut to fit MaxOutputChars`, `Truncation keeps both the head and the tail` |
| 9 | Parsing only the canonical layout | An indented `LINES=` header was ignored, so a truncated paste could run | `Tolerates an indented header block` |
| 10 | Sampling bias at the boundary | A short ANSI file ending in a high byte looked like truncated UTF-8 | `Reads an ANSI/cp1252 file without mojibake` |
| 11 | Happy-path branch coverage | `-Append` skipped the backup that overwrite performed | `Backs up before an append too`, `Appends without truncating` |
| 12 | Trusting the transport | A truncated paste or unparseable body could reach `Invoke-Expression`; zero exit code could hide errors | `A LINES=NN header is enforced before execution`, `A SHA256 header is verified when present`, `The body is parse-validated before Invoke-Expression` |
| 13 | Invisible transport ceiling | A response that fit the payload budget was silently cut by the chat UI before the model read it | `A response advertises the chatbox limit and fits inside it`, `A declared chatbox reserves room for the response envelope`, `Set-ClipChatboxMaxLength sets and clears the ceiling` |

Two additional notes are review-only, not suite-proven: [hidden quadratic work](#14-review-only-hidden-quadratic-work) and [a test that documents a limitation](#15-a-test-that-documents-a-limitation).

---

## 1. Default-encoding bias

**Symptom.** A file containing `café` was read as `cafÃ©`, or a UTF-16 file was read as spaced-out garbage. A patch round-trip could then write the mojibake back, losing the original bytes.

**Why LLMs do it.** Modern default text handling is UTF-8 everywhere, so the generated code calls `[IO.File]::ReadAllText($path)` and assumes that is universal. Windows config files are frequently ANSI/cp1252 or UTF-16LE, often with a BOM. The model optimizes for the environment it sees most, not the one the tool targets.

**Receipt.** `Reads an ANSI/cp1252 file without mojibake`, `Reads UTF-16 and UTF-8-BOM correctly`, `Preserves a UTF-8 BOM`, `Preserves UTF-16 encoding`.

**Guard now in the code.** `Get-ClipFileEncoding` sniffs BOMs (UTF-8, UTF-16LE/BE, UTF-32), detects BOM-less UTF-16 by its alternating NUL pattern, validates UTF-8 with a strict decoder, and falls back to the system ANSI code page only for text-like bytes. `Patch-ClipFile` re-applies the original encoding and preamble on write.

**Review question.** "What encoding is this file guaranteed to be, and what happens when the guarantee is false?"

---

## 2. Bytes treated as text

**Symptom.** `Read-ClipFile` on a binary file produced a wall of replacement characters, control bytes, and enough noise to blow the output budget. Pasting that into chat is both useless and hostile to the clipboard.

**Why LLMs do it.** Text is the common case, and `.NET` will happily decode any byte sequence with replacement characters rather than throw. A model that does not explicitly test for NULs and a printable-byte ratio will never see the failure in a demo.

**Receipt.** `Detects binary content instead of rendering it as text`. The test writes 64 random bytes and asserts the output says `BINARY` or `-AsBase64`.

**Guard now in the code.** If a file is not valid UTF-8 and does not clear a printable-text ratio, `Read-ClipFile` returns `STATUS: BINARY` plus a hint to use `-AsBase64`. `Patch-ClipFile` refuses to patch a binary file at all.

**Review question.** "Show me the branch that handles a file with NUL bytes. What does the user see?"

---

## 3. Truthiness collapse

**Symptom.** `Patch-ClipFile -ReplacementBase64 ''` should delete the selected lines. Instead the empty value was rejected as missing, or silently treated as "no replacement", so nothing happened or the wrong branch ran.

**Why LLMs do it.** PowerShell conflates `$null`, `''`, `@()`, `0`, and `$false` in boolean context. A generated guard like `if (-not $ReplacementBase64)` reads as "if empty" but also matches a deliberate empty string. The mandatory-parameter attribute can reject `''` before the body even runs unless it is marked `[AllowEmptyString()]`.

**Receipt.** `Accepts an empty Base64 replacement to delete a range`; the adjacent whitespace-only test covers the other delete path.

**Guard now in the code.** The parameter is `[AllowEmptyString()]`, and the body distinguishes "invalid base64" from "zero bytes": an empty or whitespace-only replacement becomes a zero-length byte array and removes the range.

**Review question.** "For each string parameter, what should an empty string mean? Is that meaning expressible?"

---

## 4. Split/join asymmetry

**Symptom.** Replacing one line with text that ends in `\n` produced an extra blank line, shifting every later line.

**Why LLMs do it.** `"B\n" -split "\n"` yields `@('B', '')`. A join then writes `B` plus a newline, and the line-array model adds its own separator. The asymmetry is invisible unless a test asserts the resulting line count, not just the presence of `B`.

**Receipt.** `Does not add a blank line when the replacement ends in a newline`. The test patches `b` with `B\n` and asserts the file still has three lines.

**Guard now in the code.** `Patch-ClipFile` drops the synthetic trailing empty element when the replacement text ends in a newline, and re-adds a trailing newline only if the original file had one.

**Review question.** "Write the exact line array before and after this replacement. How many elements?"

---

## 5. Boundary arithmetic

**Symptom.** `Get-ClipSaved -StartLine 99` on a one-line buffer could index past the end instead of telling the caller the range was clamped. `Read-ClipFile -StartLine 0` and `-Count 200` had the same class of edge.

**Why LLMs do it.** Range code is written for `1..N` where `1 <= StartLine <= N`. The model does not enumerate `0`, negative, `StartLine > total`, `Count = 0`, or a one-element buffer. The happy path passes.

**Receipt.** `Get-ClipSaved clamps an out-of-range StartLine`, `Clamps a range that runs past the end`, `Clamps StartLine 0 to line 1`.

**Guard now in the code.** Both readers compute `s = min(max(0, StartLine - 1), total - 1)` and `e = min(total - 1, s + max(1, Count) - 1)`, then report the effective range in the header. The header is part of the contract, so a silent clamp is visible.

**Review question.** "Give me the output for `StartLine = 0`, `StartLine = total + 1`, and an empty collection."

---

## 6. State changed before validation

**Symptom.** A destructive-action token was staged. A typo in `Assert-ClipConfirm -Token` cleared the stage before checking the token, so the correct token could no longer be used. The safety gate punished the user for the mistake it was supposed to survive.

**Why LLMs do it.** The generated flow is "read state, clear state, compare" because clearing looks like cleanup. The correct order is "read, compare, clear only on success". This is the same class as consuming a one-time password before validating it.

**Receipt.** `A wrong token does not discard a valid staged action`; the code comment says "Keep the staged action: a typo must not burn a valid token."

**Guard now in the code.** `Assert-ClipConfirm` checks presence, then expiry, then token equality. A wrong token leaves the stage intact; only a matching token clears it. An expired token is cleared deliberately.

**Review question.** "If this check fails, what state has already changed? Can the caller retry?"

---

## 7. Errors are data

**Symptom.** On a non-elevated run, `Get-ClipOfflineWindows` emitted an access-denied error into the packet instead of a clean `STATUS` line. The LLM then had to interpret a raw error record as inventory.

**Why LLMs do it.** PowerShell merges streams easily (`*>&1`), and the listener deliberately captures every stream so nothing is lost. A generated helper that calls `Get-ChildItem` or `[IO.File]::Exists` on a protected path can write an error record that becomes packet content. The model rarely asks "where does this error go in the capture?"

**Receipt.** `Get-ClipOfflineWindows does not leak access-denied when not elevated` (skipped when elevated); `Get-ClipSystemInfo does not leak an access-denied error`.

**Guard now in the code.** The scan wraps each probe in `try/catch` and uses `[IO.File]::Exists`, so a denied path is simply not a candidate. The listener also separates the authoritative `ERRORS:` count from the rendered body.

**Review question.** "List every command in this function that can write to an error stream. Where does that stream end up?"

---

## 8. Budget math counts the marker

**Symptom.** A 30,000-character result was supposed to be cut to 24,000 characters, but the final string could exceed the budget or lose its tail. Depending on where the marker was counted, the same bug appears as "too long" or "the end is missing".

**Why LLMs do it.** The marker is treated as decoration added after the budget decision, not as content that consumes the budget. The arithmetic is also self-referential: the omitted-character count changes the marker length, which changes what is omitted.

**Receipt.** `A 30000-char output is cut to fit MaxOutputChars` (length ≤ 24,000), `Truncation keeps both the head and the tail` (starts with `A`, ends with `B`, no `MIDDLE`).

**Guard now in the code.** `Format-ClipOutput` iterates the marker length until the omitted count stabilizes, reserves space for it, keeps half the budget from the head and half from the tail, and hard-clamps the result.

**Review question.** "Does the final string, including the marker, satisfy the limit? Prove it with a 30,000-char input."

---

## 9. Parsing only the canonical layout

**Symptom.** The protocol documented `LINES=` at the start of a line. A packet with the header indented (common after a copy/paste through a chat UI) was treated as body text, so the line count was not enforced and a truncated paste could execute.

**Why LLMs do it.** The model writes the parser against the exact string it just emitted. It does not consider whitespace introduced by the transport, a code block, or a user's editor. The format is treated as a schema, but the wire is text.

**Receipt.** `Tolerates an indented header block`; the parser trims each candidate header line before matching.

**Guard now in the code.** `Test-ClipPacket` trims each of the first 12 body lines, recognizes `KEY=value` headers regardless of indentation, and requires the `---` separator before treating the rest as the command. A header that cannot be parsed is an error, not a silent fallback.

**Review question.** "What whitespace can appear around this header after a copy button, a code fence, or a chat UI? Show the parser on that input."

---

## 10. Sampling bias at the boundary

**Symptom.** A short ANSI file ending in a high byte was classified as UTF-8, and the last character became a replacement character. The detector had sampled the file, seen an incomplete multibyte sequence at the end, and discarded it as a truncation artifact.

**Why LLMs do it.** Sampling is the right performance instinct, but the boundary handling is easy to get backwards. A prefix sample can end mid-character; a whole small file cannot. The model applies the prefix rule to both.

**Receipt.** `Reads an ANSI/cp1252 file without mojibake`. The code comment records the distinction: "For a whole small file, validate every byte (a lone 0xE9 is then a real invalid sequence, not a truncation artefact)."

**Guard now in the code.** `Get-ClipFileEncoding` trims an incomplete trailing sequence only when the sampled prefix is shorter than the file. For a whole small file it validates every byte, so a lone high byte falls through to the ANSI path instead of being hidden.

**Review question.** "Is this sample a prefix or the whole input? What changes at the boundary?"

---

## 11. Happy-path branch coverage

**Symptom.** `Write-ClipFile` backed up a file before overwriting it, but not before appending to it. The overwrite test passed; the append test did not exist.

**Why LLMs do it.** The model writes the branch it is thinking about and tests the same branch. Flags multiply the state space (`-Append`, `-NoBackup`, existing vs missing file, valid vs invalid base64), and generated tests often cover the default path only.

**Receipt.** `Backs up before an append too`, `Appends without truncating`, `Backs up an existing file before overwriting`.

**Guard now in the code.** The backup block runs whenever the target exists and `-NoBackup` is absent, before either the append or overwrite branch. The append path is tested for both content and backup.

**Review question.** "For every switch, give me the test matrix. Which cell is missing?"

---

## 12. Trusting the transport and the exit code

**Symptom.** A truncated paste could look complete; a body with a syntax error could be handed to `Invoke-Expression`; a command that wrote a non-terminating error could still report exit code `0`. The listener had no independent check.

**Why LLMs do it.** Models are unreliable at counting lines and hashing text, and they inherit the common belief that a zero exit code means success. The protocol therefore tends to trust the producer's claim instead of verifying the consumer's input.

**Receipt.** `A LINES=NN header is enforced before execution`, `A SHA256 header is verified when present`, `The body is parse-validated before Invoke-Expression`, `An incomplete packet is refused with a visible warning`. The listener probe in the receipt also shows `ERRORS: 1` for a packet that writes a non-terminating error.

**Guard now in the code.** `Test-ClipPacket` independently counts the body, verifies `LINES` when present, verifies `SHA256` when present, and parses the body with `[scriptblock]::Create` before execution. The response header reports `ERRORS` separately from `EXIT_CODE`/`NATIVE_EXIT_CODE`, and the listener counts `ErrorRecord` objects rather than trusting `$LASTEXITCODE`. `SHA256` remains optional and informational because a model cannot compute it reliably; it proves corruption, not authenticity.

**Review question.** "Which fields in this protocol are claims, and which are independently verified?"

---

## 13. The model cannot see the transport ceiling

**Symptom.** A result that fit the payload's own 24,000-character budget was still cut by the chat UI before the model read it. The model saw a partial packet, assumed the command had failed or the output was corrupt, and asked for the same thing again.

**Why LLMs do it.** The model reasons about the payload's limits, not the limits of the human's input box. The two budgets live in different programs, and neither side reports its number. Some UIs accept far less text than the clipboard does (Brave's Leo is one example). The model treats "I can produce it" as "the user can paste it."

**Receipt.** `A response advertises the chatbox limit and fits inside it`, `A declared chatbox reserves room for the response envelope`, `Set-ClipChatboxMaxLength sets and clears the ceiling`; the manual cross-UI check is T10 in `tests/SMOKE-TEST.md`.

**Guard now in the code.** `Set-ClipChatboxMaxLength -Chars N` declares the ceiling. `Get-ClipOutputLimit` reserves room for the response envelope, and `New-ClipResponse` re-measures the assembled packet and shrinks the body until it fits. Every output header carries `CHATBOX_MAX` and `OUTPUT_LIMIT`, even when the ceiling is undeclared (`CHATBOX_MAX: 0`), so a model can ask for a smaller page instead of guessing. `TRUNCATED: True` is the cue to paginate, not to retry the same request.

**Review question.** "What is the maximum number of characters that can travel from this program to the model, and where is that number written down?"

---

## 14. Review-only: hidden quadratic work

**Finding.** `Read-ClipFile -AsBase64` originally re-hashed the whole file on every chunk. That is invisible on a 16 KB test file and painful on a large disk image.

**Why LLMs do it.** A hash or check is easy to place inside a loop that already touches the data. The model optimizes each line, not the total cost.

**Status.** This one is a code-review finding, not a suite-proven defect; there is no timing assertion. The fix removes the per-chunk rehash. Treat it as a reminder to ask for complexity, not as a test receipt.

**Review question.** "What is the complexity of this loop, and what is the largest input it will see?"

---

## 15. A test that documents a limitation

**Finding.** The destructive-action gate can be satisfied inside a single packet: a payload can call `Request-ClipConfirm`, read the token from its own output, and call `Assert-ClipConfirm` before the user ever sees it. The test `The gate can be satisfied inside one packet (documents the limitation)` passes because the behavior is known and documented, not because it is safe.

**Why this matters.** A green suite is not a security proof. Tests encode both desired behavior and accepted limitations. If a test name says "documents the limitation", read it as a warning, not a guarantee.

**Review question.** "Which passing tests describe a limitation rather than a guarantee?"

---

## The checklist to apply to the next LLM patch

1. **Encoding:** What is the input encoding, and what happens on ANSI, UTF-16, and BOM?
2. **Binary:** Where is the NUL/printable check, and what does the user see instead of the bytes?
3. **Empty values:** For every string parameter, can `''` express a real operation?
4. **Boundaries:** What are the results for `0`, `total + 1`, empty input, and one element?
5. **Ordering:** Does any check mutate state before it validates?
6. **Streams:** Which commands can write errors, and do those errors become packet data?
7. **Budgets:** Does the final output, including markers, satisfy the limit?
8. **Layout:** What whitespace can the transport add, and does the parser tolerate it?
9. **Sampling:** Is this a prefix or the whole input, and does the boundary rule reflect that?
10. **Branches:** For every switch, which combination has no test?
11. **Claims vs checks:** Which protocol fields are verified independently?
12. **Transport ceiling:** What is the largest paste the chat UI accepts, and is that number declared?
13. **Complexity:** What is the cost on the largest realistic input?
14. **Limitations:** Which tests pass because the limitation is accepted?

If a patch cannot answer one of these, it is not ready. That is the whole finding.

---

## Reproducing the receipts

From the repository root:

```
powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-tests.ps1 -StrictSpec
powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-tests.ps1 -IncludeIntegration
powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-tests.ps1 -IncludeSlow -StrictSpec
```

The last recorded runs are in [`tests/receipts/v0.2.0-test-runs.txt`](tests/receipts/v0.2.0-test-runs.txt). The suite exits non-zero on a normal `FAIL`, and with `-StrictSpec` also on any remaining `XFAIL`/`SPEC`/`XPASS`/`XSPEC`.

**What the receipts do not cover.** The real Windows/WinPE clipboard backend, the console beeps and title, offline hive/BCD operations, SFC/DISM, and whether a particular chat UI honors its declared input ceiling are not exercised by the default suite. Use [`tests/SMOKE-TEST.md`](tests/SMOKE-TEST.md) for those; T10 checks the chatbox ceiling against the real UI. A green automated suite plus a green smoke test is the honest bar; either one alone is a partial claim.
