# Monolith status

Tick boxes in the same PR as the work. A **device** gate is ticked only after
Addy confirms it on the phone.

## Phase 0. Bootstrap
- [x] Toolchain works in the session (or noted as blocked; CI used instead)
- [x] `bootstrap.sh` run and committed
- [x] Edge imported with full history (`sync-upstream.sh --initial`)
- [x] Guards, analyze and smoke tests pass locally
- [x] PR merged with a merge commit; CI green incl. full upstream suite (merged 2026-12-11 as `65ec4d2`; full suite green on `main` after PR #4, run 48730651096)
- [x] ~~Release keystore and repo secrets created (Addy)~~ Replaced by the committed personal key (Phase 2a, ADR 0005)

## Phase 1. Flavour and first install (N1 minimum)
- [x] `monolith.gradle` + build.gradle.kts hook; applicationId confirmed (`dev.monolith_v2.strap`, 2026-12-11)
- [x] Flavour manifest label; icon in place
- [x] `lib/monolith/monolith.dart` + main.dart hook + test
- [x] CI release-signed APK artifact (every CI run since Phase 2a, committed personal key)
- [ ] **device:** paired, overnight drain landed, Today shows sleep and HRV

## Phase 2. Trim (N2, N3, N4)
- [x] N2 4.0-only pairing list + test (scan, first-run and sensor lists; `test/monolith/visible_bands_test.dart`)
- [x] N3 no Firebase (`monolith/features/no-firebase`), 0 firebase classes
- [x] N4 permission trim, `monolith/expected-permissions.txt`
- [ ] **device:** pairing shows only WHOOP 4.0; overnight drain OK

## Phase 3. Data safety (N7, N8, N9)
- [x] `monolith.db` + settings screen + banners + platform channel
- [x] N9 firmware log and alert (gen4 HELLO hook)
- [x] N8 WHOOP app guard
- [x] N7 raw export, manual and automatic, manifest + hashes
- [ ] **device:** DuckDB row counts match; next-day auto export present

## Phase 4. Background on One UI (N5)
- [x] Battery/bucket/association checks + deep links (`lib/monolith/background/`, `MonolithBackground.kt`)
- [x] Last-drain warning (6 h, on top of edge's 12 h/48 h `StalenessTier`), longest gap in 24 h, `SOAK_LOG.md`
- [ ] **device:** 7-night soak logged, no gap over 6 h (edge 0.14 reminders/one-time alarms hidden until then)

## Phase 5. Tasker/KWGT (N6)
- [x] Opt-in Tasker plugin + JVM tests
- [x] `monolith/docs/KWGT.md`
- [ ] **device:** widget updates after sync; absent shows "—", never 0

## Phase 6. Keep it alive (N10)
- [x] Replay test (skips when absent) + `--dry-run` sync + CI corpus step
- [ ] **Addy:** private `Monolith-corpus` repo, `MONOLITH_CORPUS_TOKEN`, first capture (CORPUS.md)
- [x] First monthly upstream sync completed via the script (PR #15)
- [x] Edge's `.noopbak` import checked on a real Android noop backup (cloud, 2026-12-16)
- [ ] **device:** import the same `.noopbak` on the phone (Settings > Import); days and scores match the cloud run
- [ ] **device:** overnight drain and morning scores with App lock on; prompt says "Unlock Monolith"
