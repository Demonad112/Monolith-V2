<!-- SPDX-License-Identifier: AGPL-3.0-only -->
# Where Monolith stands

Last updated 2026-12-16 (real noop backup import checked in the cloud; reminders released in PR #21; device Gates 1 to 6 pending with Addy). Tick-box progress lives in
`STATUS.md`; this file says what's true right now and what comes next.

## On main

- Edge `06a0335` (Demonad112/Edge, v0.13.0+83) merged at the repo root with full
  history. `monolith/UPSTREAM` holds that SHA. Merged via PR #1 as a real merge
  commit (`65ec4d2`), so later upstream syncs have a merge base.
- Scaffolding: `CLAUDE.md`, `Makefile`, docs, ADRs, guard and sync scripts,
  `.github/workflows/monolith-ci.yml` and `monolith-release.yml`, `.claude/settings.json`.
  Edge's own workflows and `FUNDING.yml` are removed, except `build.yml`, which
  stays (edge's tests read it) with its tag trigger hooked off.
- Phase 1 (PR #2): `monolith` product flavour with applicationId
  **`dev.monolith_v2.strap`** (Addy asked for `dev.monolith-V2.strap`; hyphens
  aren't valid in an applicationId), label "Monolith", placeholder slab icon,
  `lib/monolith/monolith.dart` (`isMonolith`, `MonolithBootstrap.init()`), and
  two hooks: `android/app/build.gradle.kts`, `lib/main.dart`.

## Phase 2 (PR #5, merged as `acc70bc`)

- **N2:** `lib/monolith/config.dart` `visibleBands()` filters edge's three
  pairing lists (scan, first-run band list, sensor categories) to WHOOP 4.0.
  Chest straps, rings and WHOOP 5/MG are hidden too; `kBandRegistry` and the
  engine are untouched.
- **N3:** `monolith/features/no-firebase` on. `apply-no-firebase.sh` (now stamps
  a hook marker on the copied bridge) dropped 4 `firebase_*` packages and
  `lib/firebase_options.dart`. Local release APK: 0 `com/google/firebase` packages.
- **N4:** flavour manifest removes `REQUEST_INSTALL_PACKAGES`, ota_update's
  provider, receiver and library permissions (`INSTALL_PACKAGES`,
  `ACCESS_WIFI_STATE`, `READ/WRITE_EXTERNAL_STORAGE`), `READ/WRITE_CALENDAR`
  and the notification listener. `MonolithConfig.hides()` closes the relay row,
  the Calendar and AI coach rows in Connected apps, and the coach chip on Today.
  50 permissions remain, pinned in `monolith/expected-permissions.txt`.
- 10 new hooks (19 upstream files touched, all allowlisted). Overlay tests 12/12;
  30 edge pairing/telemetry/F-Droid-seam test files (488 tests) pass locally.

## Phase 2a (personal signing key, branch `claude/phase-2a-personal-key`)

PR #6. Addy decided to commit the key
while the repo stays public (ADR 0005).
- `android/app/monolith-personal.jks` (RSA 4096, alias `monolith`, password
  `monolith-personal`), tracked with `git add -f` past edge's `*.jks` ignore.
- `monolith.gradle`: signingConfig `monolith` for every build type (it runs after
  edge's buildTypes, so it replaces edge's key.properties/debug fallback).
- CI builds and uploads a signed **release** APK on every run (PRs and `main`);
  the release workflow builds from the committed key. No repo secrets.
- CLAUDE.md allows this one keystore; still no other keys, `key.properties` or
  `google-services.json`. Repo-is-public rule added.
- Any APK installed before this (debug-signed) needs one uninstall; from here on
  every build installs over the last.

## Phase 3 (PR #8, branch `claude/project-thread-ylp4lt`)

Started as draft PR #7 (`claude/phase-3-data-safety`, close it once #8 is
merged). Overlay tests 44 (32 new; 2 DST tests skip in UTC and run in CI's
second pass under `TZ=America/Edmonton`). Gate 3 device checklist is in PR #8.
- `lib/monolith/db/monolith_db.dart`: `monolith.db`, v1 ladder,
  `mono_firmware_log` and `mono_export_log`.
- N9 `firmware_watch.dart` + `hooks.dart`: `MonolithHooks.onGen4Hello(h)` hooked
  in `ble_engine.dart` gen4 HELLO branch (sync, `unawaited`, catches all).
  Baseline on first build, then row + `NotificationCenter.emit` (device,
  dedupe `monolith:firmware:<build>`) + banner until acknowledged.
- N8 `whoop_guard.dart`: `com.whoop.android` in flavour manifest `<queries>`,
  Kotlin `isPackageInstalled`; banner while installed, one notification per
  local day (day pref spent only on a real present).
- N7 `export/`: `raw_export.dart` (pure; CSV + SHA-256 + zip + manifest in
  `Isolate.run`), `raw_reader.dart` (SELECT-only by local-day bounds from
  `localDayStartSec/EndSec`), `raw_exporter.dart` (auto: one zip per finished
  day not yet logged, to edge's backup folder via its `openstrap/backup_folder`
  channel or `backupDirectory()`; at-risk days within 1 day of pruning; manual
  range export).
- `daily.dart`: first pass 90 s after start, then hourly; export 2 min after
  each SYNC_COMPLETE (Kotlin receiver on edge's implicit broadcast); guard at
  open/resume and daily.
- UI: `ui/monolith_settings.dart` (export, firmware history, guard, about) via
  a row in Settings > Data; `ui/banners.dart` on Today.
- Kotlin: `android/app/src/monolith/kotlin/wtf/openstrap/openstrap_edge/MonolithChannels.kt`
  (edge's package, so the EdgeApplication hook is one line). The SYNC_COMPLETE
  receiver is `RECEIVER_NOT_EXPORTED` on API 33+ and reports to the newest
  engine's channel; it also stores `last_sync_complete_ms` (Phase 4 reads it).
- Empty days: the automatic export skips a finished day with no rows and never
  logs it, so late rows still get exported; a manual range writes header-only
  CSVs for empty days inside it (`covered_s: 0`). Decided in PR #8, tested.
- New hooks: `ble_engine.dart`, `EdgeApplication.kt`; extra lines in
  `home_screen.dart`, `settings.dart`. All allowlisted.

## Phase 4 (N5, One UI background)

- `lib/monolith/background/background_checks.dart`: battery optimisation and
  background restriction from edge's `AndroidBackground` (not duplicated);
  standby bucket, companion association count and notifications from
  `MonolithBackground.kt` through `monolith/native`. Bucket <=30 ok, 40 warn,
  >=45 fail. An OS answer of "don't know" is `unknown`, never a failure.
  Samsung's Sleeping / Deep sleeping lists have no API: a `manual` row on
  Samsung says where to look. Every failing row has a fix: edge's battery
  dialog, App info (`ACTION_APPLICATION_DETAILS_SETTINGS`, where One UI keeps
  Battery > Unrestricted), notification settings, or edge's CDM association.
  No guessed Samsung component names (PLAN: verify on device first).
- `drain_watch.dart`: a drain is edge's SYNC_COMPLETE (complete offloads
  only). The Kotlin receiver now also keeps the last 400 drain times
  (`drain_history_ms` prefs). Stale = paired and last drain > 6 h; banner on
  Today plus one notification per stall (key `monolith:drain_stale:<last ms>`
  through `NotificationCenter.emit`; quiet hours don't spend it). Edge's own
  `checkSyncStaleness` (record frontier, 12 h quiet / 48 h notify) is left as
  is: ours is the tighter overnight check keyed on drains, so an off-wrist
  strap that drains with nothing new isn't a stall.
- Longest gap in the last 24 h ignores time before the first recorded drain
  (unknown, not counted); no drains shows "—".
- Runs at app open and resume, hourly, and after each SYNC_COMPLETE
  (`daily.dart`). Settings > Monolith has a "Background sync" group.
- No new hooks. Kotlin logic is thin (OS reads, prefs list), so no JVM tests;
  the decisions are in Dart and tested (`background_checks_test`,
  `drain_watch_test`).

## Phase 5 (Tasker/KWGT, N6, branch `claude/project-thread-0j8cl5`)

- Tasker action "Monolith: get metrics", hand-rolled on the Locale/Tasker plugin
  protocol instead of joaomgcd's library (ADR 0006: the library adds an
  always-exported `specialUse` foreground service and a permission).
- `MetricsFeed.kt` (pure): edge's home_widget snapshot (`readiness`, `strain`,
  `sleep_min`, `hrv`, `rhr`, `batt_pct`/`batt_at`, `ring_*_why`,
  `overnight_why`, `vitals_only`, `has_data`, `updated_at`) plus
  `last_sync_complete_ms` from MonolithChannels -> 24 `%mono_*` variables
  (value, `_status`, `_reason`). Same 26 h freshness rule as edge's widgets.
  No Dart listener and no new hook were needed: everything is already in prefs.
- `MonolithTasker.kt`: edit activity-alias and FIRE_SETTING receiver ship
  `enabled=false`; Monolith settings > Tasker feed enables both. Answers in the
  ordered broadcast's result extras, or Tasker's explicit completion intent.
- JVM tests: `android/app/src/testMonolith/.../MetricsFeedTest.kt` (14), run in
  CI's apk job. Dart: `test/monolith/tasker_channel_test.dart`.
- `monolith/docs/KWGT.md`: Tasker profiles (SYNC_COMPLETE intent + 30 min), KWGT
  Send Variable steps, formulas, Gate 5 checklist. KWGT syntax unchecked on device.
- Permissions unchanged (no new one).

## Phase 6 (N10 and upstream syncs, same branch as Phase 5, PR #10)

- `test/monolith/corpus_replay_test.dart` + `test/monolith/corpus/replay.dart`:
  notifications (hex per line) -> protocol `FrameReassembler` -> valid inners ->
  edge's `decodeSubstrate` -> summary (counts, ts range, HR/R-R totals,
  SHA-256 of the substrate) compared to the case's `expected.json`.
  `UPDATE_CORPUS=1` pins new cases. Corpus from `$MONOLITH_CORPUS` or
  `../Monolith-corpus`; skips when absent. Three harness self-tests (one public
  v24 record from edge's tests) always run.
- CI clones `Demonad112/Monolith-corpus` when the `MONOLITH_CORPUS_TOKEN`
  secret exists. Layout and capture steps: `monolith/docs/CORPUS.md`.
- `sync-upstream.sh --dry-run` (`make sync-dry` points it at OpenStrap/edge):
  real merge in a throwaway worktree, kAlgoVersion check, hook guard, discard.
  Dry run 2026-12-11: OpenStrap/edge `0d88b34`, 29 commits ahead of our
  `06a0335`, merges clean, 21 upstream files touched (all allowlisted),
  kAlgoVersion unchanged (147), analyze clean, overlay tests pass. The fork
  (Demonad112/Edge) was still at `06a0335`.

## First upstream sync (PR #15, `upstream-sync: edge dc70723`)

- OpenStrap/edge `06a0335` -> `dc70723`, 45 commits: app lock (`local_auth`),
  voice cues (`audioplayers`, packs downloaded on demand by edge, opt-in),
  intervals on any workout, pt-BR, DB busy-timeout fix. kAlgoVersion unchanged
  (147); protocol and analytics pins unchanged. Clean merge, no hook changes.
- Merged straight from OpenStrap/edge (`--url`): the session's GitHub proxy
  refuses `merge-upstream` on the fork. `monolith/UPSTREAM` now records the
  OpenStrap URL; the fork needs one "Sync fork" click to catch up.
- The full suite caught two Phase 3 SharedPreferences keys missing from edge's
  backup policy tables. Overlay state moved to `monolith.db` v2 `mono_kv`
  (`getValue`/`setValue`); the overlay keeps no SharedPreferences keys.

## Second upstream sync (`upstream-sync: edge e579b80`)

- OpenStrap/edge `dc70723` -> `e579b80` (v0.14.0+86), 86 commits: one-time
  alarms and medication/habit reminders (notification budget under Android's
  64), compare days, custom two-metric chart, focus timer that buzzes the
  band, gen5 BLE arm/registration fixes, drained-empty marker in strap clock,
  many UI/l10n review fixes. kAlgoVersion unchanged; protocol and analytics
  pins unchanged; no new packages, `pubspec.lock` unchanged.
- Clean merge apart from README (ours wins by script). 22 upstream files
  touched, all allowlisted; no hook needed re-applying.
- Checked: guards, analyze, overlay tests (UTC and America/Edmonton), edge's
  full suite locally and in CI's `upstream-suite`.

## Reminders released (2026-12-15)

- PR #20 hid edge 0.14's one-time alarms, habit reminders and per-dose
  "Remind me" until the soak. Addy chose to skip the device gates and release
  them, so PR #21 reverts #20's code (enum value, 4 hook lines, allowlist,
  test). Edge's behaviour is back as shipped upstream.

## noop backup import checked (2026-12-16)

- Addy's real `.noopbak` (Android noop, about 6 months, 84 MB zip / 357 MB
  SQLite) run through edge's own `NoopImporter.importFile` in a local,
  uncommitted test under `TZ=America/Edmonton`. The file was kept in the
  session scratchpad and deleted with it; nothing from it is in the repo.
- Result: every local day that holds HR samples was derived (no gaps), no
  corrupt tables, no late or stranded rows, about 3.5 min on the cloud box.
- The Android schema differs from the iOS one edge's comments describe:
  `spo2Sample` (red/ir) and `respSample` are populated, `stepSample` is empty
  (so 0 banked steps, nothing estimated). Edge probes every table, so it reads
  fine; no overlay or fork change is needed.
- Readiness stays "—" on the imported days: edge needs 4 nights of
  ln-RMSSD baseline (and 14 for the composite) and the backup is sparse. That
  is edge refusing to fabricate, as it should; it fills in once Monolith has
  drained enough nights itself.
- edge derives its own sleep, RHR and RMSSD from the raw channels and ignores
  noop's `dailyMetric`, so numbers differ from what noop showed. Expected.
- Device check (STATUS Phase 6): import the same file on the phone.

## Review follow-ups (PR #18, supersedes Codex PR #17)

- CI and release ran `apk-report.sh ... | tee` under GitHub's default
  `bash -e` (no pipefail), so a permission diff printed `::error::` and the
  job still passed. `main` had been missing `USE_BIOMETRIC`/`USE_FINGERPRINT`
  (local_auth, app lock) since the dc70723 sync. Steps now run with
  `shell: bash` (pipefail) and the permission list is updated.
- Release: preflight runs in the first step; on Run workflow the tag is
  created via the refs API only after the APK is verified (fails if it
  already exists), then the remote tag is checked against the built SHA and
  `gh release create --verify-tag` publishes.
- App lock prompt: `monolithBrand()` in `config.dart` swaps "OpenStrap" for
  "Monolith" in the credential prompt (lock screen and enable), all locales;
  hooks in `app_lock.dart` and `settings.dart`.
- Not taken from #17: the Voice cues label swap. It's an edge UX change, not
  a Monolith need, so it belongs upstream if anywhere.

## Diagnostics (local crash log, branch `claude/project-thread-ydcdpn`)

- `lib/monolith/diag/crash_log.dart` wraps `FlutterError.onError` and
  `PlatformDispatcher.onError` (edge's handlers still run) and appends JSONL to
  `<external files>/monolith/diag/crash.jsonl`; capped at 1 MB/file (keeps the
  newer half), 100 records per run, same error once a minute.
- `MonolithDiag.kt` (installed from `MonolithChannels.register`): JVM uncaught
  crashes into the same file, `ApplicationExitInfo` (API 30+, ANR/native traces
  up to 64 KB) into `exits.jsonl`, and one `drains.log` line per SYNC_COMPLETE.
  `soak-pull.sh` (PR #11) reads this folder over `adb pull`.
- On by default so the soak captures with no setup; a file `off` in the folder
  (Settings > Monolith > Diagnostics switch) stops Dart and Kotlin both. No
  network. Export writes a zip to the backup folder; Share opens the system
  share sheet (share_plus, already an edge dependency); Clear deletes the logs.

## Verified (Claude Code cloud session, Flutter 3.41.6)

- `flutter pub get`: `pubspec.lock` unchanged.
- `make guards`: 9 upstream files touched, all allowlisted with markers; licence clean;
  protocol pinned at `d05b4df` (protocol main is at `c8f2d79`; expected lag).
- `flutter analyze`: no issues.
- Tests: Phase 0 smoke tests, `test/monolith` (5), and the 29 edge tests that
  scan source files (main.dart, manifests, Gradle, lib/): all pass.

## Not verified yet

- **CI** first ran on PR #3 (2026-12-11), after fixing a workflow that GitHub
  refused to parse (job-level `hashFiles()`). Guards, analyze, overlay tests and
  the `apk` job passed. The debug APK's report shows
  `package: name='dev.monolith_v2.strap'` and `application-label:'Monolith'`,
  so the flavour Gradle file works.
- **First signed release APK** comes from the Phase 2a PR's CI run.
- **Edge's full test suite** first ran on `main` on 2026-12-11: 2,166 passed,
  4 skipped, 1 failed. The failure was ours: `test/release_prerelease_tag_policy_test.dart`
  reads `.github/workflows/build.yml`, which Phase 0 had deleted. PR #4 keeps
  that file with its tag trigger replaced by `workflow_dispatch`. Confirmed:
  full run on `main` after PR #4 (run 48730651096) passed all 6 shards.

## Next, in order

1. **Claude Code:** next monthly upstream sync (prompt in HANDOFF.md), mid-January 2027.
   Last checked 2026-12-16: OpenStrap/edge 1 commit past `e579b80` (`415e32b`), so no
   early sync.
2. **Addy, device:** Gates 1 and 2 (Phase 2 PR), Gate 3 (PR #8), Gate 4 (7-night
   soak, `SOAK_LOG.md`), Gate 5 (`KWGT.md`), with the signed release APK from
   `main`'s CI artifact.
3. **Addy:** Gate 6 corpus setup (`CORPUS.md`).

## Build environment (cloud)

Environment "Monolith V2" was fixed on 2026-12-11: `ANDROID_HOME=/opt/android-sdk`,
setup script installs JDK 17, Flutter 3.41.6 at `/root/flutter`, SDK 36 +
NDK 28.2.13676358, and a Gradle init script that serves Maven Central from
Google's GCS mirror (Maven Central returns 429 to this sandbox) without hiding
the Gradle plugin portal. A local `flutter build apk --flavor monolith --release`
works (about 9 minutes cold, 2 warm). The env PATH still lists
`/root/Android/Sdk/...` (sessions can't set PATH; fix it in Settings).

## Decisions in force

- Upstream is merged, never subtree'd or squashed (ADR 0001). PRs titled
  `upstream-sync:` merge with "Create a merge commit".
- Overlay tables go in `monolith.db`, never in edge's schema (ADR 0004).
- Local only, personal use, no telemetry (ADR 0003, 0002).
- applicationId `dev.monolith_v2.strap` is final once installed.
- Personal key committed; rotate before sharing the APK (ADR 0005).

## Release and dev workflow (PR from `claude/project-thread-0hvlfn`)

- `monolith-release.yml`: tag `vX.Y.Z[-rcN]` on `main` publishes
  `monolith-<ver>-arm64.apk` to a GitHub Release once CI is green on that
  commit; Obtainium tracks it. How-to and the exact branch protection for
  `main`: `monolith/docs/RELEASE.md`. Branch protection is not applied yet:
  this session's GitHub proxy refuses the protection API, so Addy applies it.
- `make soak-pull` / `soak-pull.ps1`: Gate 4 morning pull on the PC. Each run
  appends its row to `~/monolith-soak/soak-log.md` (night number counts up);
  `--once`/`-Once` makes it safe on a timer. Task Scheduler and cron setup:
  `monolith/docs/SOAK_SCHEDULE.md`.
- Release can also start from Actions > monolith-release > Run workflow
  (version input); cloud sessions can't push tags (proxy 403), so v1.0.0 is
  started by Addy that way.
