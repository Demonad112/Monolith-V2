<!-- SPDX-License-Identifier: AGPL-3.0-only -->
# Capture corpus (N10)

Real WHOOP 4.0 captures, replayed in CI through protocol's framing and edge's
decode point (`decodeSubstrate`), so a protocol bump, an upstream sync or a
strap firmware change that moves decoded data fails a test instead of a night.

Captures are Addy's biometric data. They live in a **private** repo,
`Demonad112/Monolith-corpus`, never in this public one (CLAUDE.md, Privacy).
Without it the replay test skips; its harness self-tests still run.

## Layout (in Monolith-corpus)

```
cases/
  2026-12-live-wrist/
    notifications.hex   # one BLE notification payload per line, hex
    expected.json       # written once by UPDATE_CORPUS=1, then pinned
    README.md           # optional: firmware build, what was happening
```

`notifications.hex`: blank lines and `#` comments are skipped; if a line has
several fields (`<ts_ms> <hex>`, comma or space separated) the last one is the
payload. Payloads are the raw notifications from the strap's data
characteristic, in arrival order, one BLE session per case (one
`FrameReassembler`, as on the phone).

`expected.json` pins counts (notifications, frames, valid and lost frames,
resyncs, 1 Hz records), the first and last record time, HR and R-R totals, and a
SHA-256 of the decoded substrate. Any change to any decoded value changes the
hash.

## Capturing

With OpenStrap/research (MIT, Python, bleak) on a Linux laptop:
1. Disconnect the phone first: the strap takes one central.
2. Prefer short `live` captures. A `sync` from the laptop ACKs and trims the
   strap's flash, so that window never reaches the phone; check research for a
   no-ACK mode before any history capture.
3. Never use `--force-optical` casually (it can leave the LED on) and never send
   dangerous opcodes (force-trim, reboot, power-cycle, firmware load).
4. Write the notification payloads, one hex line each, to
   `cases/<name>/notifications.hex`.
5. Note the strap firmware build (Monolith settings > Strap firmware) in the
   case README.

## Running

```bash
git clone git@github.com:Demonad112/Monolith-corpus.git ../Monolith-corpus
flutter test test/monolith/corpus_replay_test.dart            # finds ../Monolith-corpus
MONOLITH_CORPUS=/path/to/corpus flutter test test/monolith/corpus_replay_test.dart
UPDATE_CORPUS=1 flutter test test/monolith/corpus_replay_test.dart    # pin new cases
UPDATE_CORPUS=all ...   # re-pin every case: only after checking WHY they moved
```

## CI

`monolith-ci.yml` clones the corpus when the repo secret
`MONOLITH_CORPUS_TOKEN` exists (a fine-grained token with read-only Contents
access to Monolith-corpus only) and points `MONOLITH_CORPUS` at it. No secret,
no clone, and the test skips.

## Gate 6 (Addy)
- [ ] Create the private repo `Demonad112/Monolith-corpus` and the
      `MONOLITH_CORPUS_TOKEN` secret.
- [ ] Add at least one `live` capture case, pin it with `UPDATE_CORPUS=1`, push.
- [ ] CI's "Private capture corpus" step clones it and `replay <case>` passes.
