# Monolith build plan

Monolith is a WHOOP 4.0 Android app built on OpenStrap edge. This plan takes the
repo from an empty `Monolith-V2` to a hardened daily driver in seven phases.
Each phase is one branch and one PR, ends at a gate, and leaves the app
installable. Read `CLAUDE.md` (rules), `monolith/docs/SPEC.md` (what and why)
and the ADRs in `monolith/docs/adr/` before starting a phase.

Feature IDs N1 to N10 come from the spec. Phase numbers here supersede the
spec's five-phase outline (see "Changes from the spec" at the end).

## How to work through this plan

1. Do one phase per PR. Start by reading `monolith/docs/STATUS.md`, and tick its
   boxes in the same PR as the work.
2. Before writing any feature, grep edge for an existing implementation
   (`rg -n '<concept>' lib android`). Edge moves fast and may already have it.
3. Every edit to an upstream (edge) file is a hook: marked with
   `MONOLITH-HOOK(<id>)` and listed in `monolith/hooks.allowlist` in the same
   commit. Everything else lives in the overlay paths.
4. Gates marked **device** need Addy's S23 Ultra and WHOOP 4.0. Claude Code
   writes the checklist into the PR description, merges once CI is green and
   moves on to the next phase without waiting; Addy runs the checklist when he
   can, and a failure comes back as a fix PR.
5. Run before every push: `make guards analyze test-overlay`.

## Phase 0. Bootstrap the repo

**Goal:** Monolith-V2 holds edge with full history, our scaffolding, and CI.
No app changes yet.

**Precondition:** the handoff files are already on `main` (Addy uploads them;
see HANDOFF.md). `monolith/scripts/` exists.

**Steps**

1. Toolchain for this session (Flutter only; APKs come from CI):
   ```bash
   bash monolith/scripts/setup-toolchain.sh
   export PATH="$HOME/flutter/bin:$PATH"
   ```
   If downloads are blocked (github.com, storage.googleapis.com, pub.dev), say
   so in the PR and continue: CI is the source of truth for analyze and tests.
2. Move the staged dotfiles into place and commit:
   ```bash
   bash monolith/scripts/bootstrap.sh
   git commit -m "Bootstrap Monolith scaffolding (CI, Claude settings)"
   ```
3. Import edge with its full history (creates `upstream-sync/<date>-<sha>` when
   run on main; on a `claude/...` branch use that branch):
   ```bash
   bash monolith/scripts/sync-upstream.sh --initial
   ```
   The only expected conflict is README.md, which the script resolves to ours.
   The script unshallows the clone first; a shallow merge can't be pushed.
4. `flutter pub get`. `pubspec.lock` must not change. If it does, check that no
   `pubspec_overrides.yaml` exists, then investigate before committing.
5. Local checks:
   ```bash
   bash monolith/scripts/check-hooks.sh        # expect 7 upstream files touched
   bash monolith/scripts/check-licence.sh
   flutter analyze
   flutter test test/ack_commit_sync_full_test.dart test/absence_reason_test.dart
   ```
6. Push and open a PR titled `upstream-sync: import edge <sha> (Phase 0)`. The
   title makes CI run edge's full 6-shard suite.
7. In the PR description, tell Addy:
   - Merge with **Create a merge commit**. Squash or rebase drops the edge
     parent and breaks every later sync and the hook guard.
   - Signing needs nothing from Addy: the personal key is committed (see
     "Signing" below).

**Files:** `.github/workflows/monolith-*.yml`, `.claude/settings.json`,
`monolith/UPSTREAM`, plus all of edge.

**Gate 0**
- CI green: guards, analyze, overlay tests (none yet), full upstream suite.
- `git log --graph -3` shows a two-parent merge whose second parent is edge's head.
- `monolith/UPSTREAM` holds that edge SHA.

### Signing (Phase 2a, ADR 0005)

One personal key, committed on purpose at `android/app/monolith-personal.jks`
(RSA 4096, validity 10000 days, alias `monolith`, store and key password
`monolith-personal`). `android/app/monolith.gradle` defines signingConfig
`monolith` and uses it for every build type, so local builds, PR runs and
`main` all produce APKs with the same signature that install over each other.
No repo secrets.

The key is public while the repo is: anyone could sign an APK that Android
accepts as an update to this one. Acceptable for an app that only Addy installs,
from his own builds. Before the APK goes to anyone else, rotate to a private key
(ADR 0005): a new key means one uninstall, so export the database first
(`allowBackup=false`).

## Phase 1. Monolith flavour and first install (N1, minimum)

**Goal:** a release-signed `Monolith` APK with its own applicationId and icon,
running edge unchanged, paired to the strap. The applicationId is fixed here
because changing it after the first install means migrating the database.

**Steps**

1. `android/app/monolith.gradle` (Groovy, so it can use the `android {}` DSL
   when applied from edge's Kotlin script):
   ```groovy
   // SPDX-License-Identifier: AGPL-3.0-only
   android {
       flavorDimensions "brand"
       productFlavors {
           monolith {
               dimension "brand"
               applicationId "dev.monolith_v2.strap"   // set 2026-12-11; never change after the first install
               resValue "string", "app_name", "Monolith"
           }
       }
   }
   ```
   Hook, right after edge's `android { ... }` block in
   `android/app/build.gradle.kts`:
   ```kotlin
   apply(from = "monolith.gradle") // MONOLITH-HOOK(P1): flavour, identity, overlay source set
   ```
   From now on every build passes `--flavor monolith` (the Makefile does).
2. `android/app/src/monolith/AndroidManifest.xml`: override the label
   (`android:label="@string/app_name"` with `tools:replace="android:label"`).
   The launcher icon in `android/app/src/monolith/res/` already ships in this
   handoff (placeholder slab artwork); Addy can replace it later.
3. Dart entry point `lib/monolith/monolith.dart`:
   - `bool get isMonolith => appFlavor == 'monolith';` (`package:flutter/services.dart`).
     Off in `flutter test`, so edge's suite runs edge's behaviour.
   - `MonolithBootstrap.init()`: no-op unless `isMonolith`; bounded with the
     same timeout helper edge uses for its pre-`runApp` inits; never throws.
   Hook in `lib/main.dart`, just before `runApp`:
   ```dart
   await MonolithBootstrap.init(); // MONOLITH-HOOK(P1): overlay startup
   ```
4. `test/monolith/bootstrap_test.dart`: init is a no-op without the flavour and
   never throws.
5. CI `apk` job now builds. Download the artifact (release-signed on main).

**Gate 1**
- CI green; `apk-report.txt` shows `package: name='dev.monolith_v2.strap'` and
  label `Monolith`.
- **device:** `adb install -r monolith-*.apk`, onboard, pair the WHOOP 4.0,
  complete the companion-device association prompt, set battery to
  Unrestricted. After one night: a full overnight drain landed without opening
  the app, and Today shows sleep and HRV.

## Phase 2. Trim to WHOOP 4.0 and no Google telemetry (N2, N3, N4)

**N2: 4.0-only device list.** `lib/monolith/config.dart` exposes
`List<BandEntry> visibleBands(List<BandEntry> all)`: the WHOOP 4.0 entry
(`kWhoopGen4`) only when `isMonolith`, otherwise unchanged. Hooks (edge has
three lists as of 06a0335): `addDeviceScanEntries()` in
`lib/ui2/pairing/add_device_flow.dart` (the scan), `firstRunBandEntries()` in
`lib/ui2/pairing/pair_band_view.dart` (first-run band list) and the
notify-entry list in `lib/ui2/pairing/device_picker.dart` (sensor categories,
so chest straps and rings are hidden too). The engine, `kBandRegistry` and
`kFramedBands` stay untouched. Test: `test/monolith/visible_bands_test.dart`.

**N3: no Firebase.** Edge already maintains the recipe (its F-Droid draft):
```bash
mkdir -p monolith/features && touch monolith/features/no-firebase
bash monolith/scripts/apply-no-firebase.sh && flutter pub get
```
Allowlist `pubspec.yaml`, `pubspec.lock`, `lib/telemetry/firebase_bridge.dart`,
`lib/firebase_options.dart`. The script stamps a `MONOLITH-HOOK(N3)` line on the
copied bridge so the hook guard accepts it. The Firebase Gradle plugins stay
declared in edge's Gradle files but are applied only when a real
`google-services.json` exists, which this repo never commits. The sync script re-applies this after every
upstream merge. ML Kit (`mobile_scanner`, food barcodes) stays unless Addy asks;
edge's `docs/fdroid/barcode_reader.floss.dart` is the swap if he does.

**N4: permission trim.** In `android/app/src/monolith/AndroidManifest.xml`
(flavour manifests outrank main, so `tools:node="remove"` works there):
- Remove `REQUEST_INSTALL_PACKAGES` and the `ota_update` install receiver. OTA
  is already off (`ENABLE_SIDELOAD_OTA` defaults false).
- Remove `READ_CALENDAR`/`WRITE_CALENDAR` and the notification-relay listener
  service, and hide their entry points (BYOK coach and relay are hidden per the
  spec's defaults) through one `MonolithConfig.hides(...)` check at each
  menu site that lists them. Each site is a hook: the relay row
  (`settings.dart` `_relaySupported`), the Calendar and AI coach rows
  (`connected_apps.dart`) and the coach chip on Today (`home_screen.dart`).
  The ECG screen's "analyse with the coach" button stays: it only opens coach
  setup, and nothing is sent without a key.
- Keep location (GPS workouts), camera (food barcode), Health Connect, BLE,
  companion, foreground-service and notification permissions.
Write the resulting list to `monolith/expected-permissions.txt`; from then on
`apk-report.sh` fails CI on any drift.

**Gate 2**
- CI green, including `apk-report.sh`: permissions match the expected list and
  0 `com/google/firebase` packages in the dex.
- Overlay tests cover `visibleBands` and `hiddenFeatures`.
- **device:** pairing offers only WHOOP 4.0; one more overnight drain lands.

## Phase 3. Data safety (N7, N8, N9) and the Monolith settings screen

**Shared pieces**
- `lib/monolith/db/monolith_db.dart`: a separate SQLite file `monolith.db` with
  its own additive, idempotent version ladder (ADR 0004). Tables
  `mono_firmware_log(seen_at, device_id, firmware, serial, hello_hex)` and
  `mono_export_log(exported_at, kind, path, from_day, to_day, rows, sha256)`.
  Never alter edge's schema.
- `lib/monolith/ui/monolith_settings.dart`: one screen for everything overlay
  (raw export, firmware history, background health, automation, about with
  "Based on OpenStrap" and the licence). One hook adds its row to the
  Profile/Settings list. One more hook places `const MonolithBanners()` on the
  Today screen (`lib/ui2/screens/home_screen.dart` at the time of writing); it renders nothing when no
  warning is active.
- Platform channel: `MonolithChannels.register(flutterEngine, this)` in
  `MainActivity.configureFlutterEngine` (hook), implemented in
  `android/app/src/monolith/kotlin/.../MonolithChannels.kt`.
- Alerts go through edge's `NotificationCenter.emit` with a fired-once key.
  Never call `NotificationService` directly (edge invariant 8).

**N9: firmware change alert.** Edge parses the 4.0 firmware build
(`HelloInfo.commit`, a 64-char hex token after the serial in the
`GET_HELLO_HARVARD` reply) but only records firmware for gen5. Hook one call in
the gen4 HELLO branch of `lib/ble/ble_engine.dart` (where `state.serial` is set
from `HelloInfo`):
```dart
MonolithHooks.onGen4Hello(h); // MONOLITH-HOOK(N9): record 4.0 firmware build
```
It must be synchronous to the caller (fire-and-forget, `unawaited`, catches
everything): no await or throw in the BLE path. First value seen is the
baseline; any later different value inserts a row and raises a notification
plus a banner. Optional and Addy's call: offer the same recording upstream to
edge (gen4 into `LocalDb.noteBandFirmware`); if merged, N9 reads edge's history
and the hook goes away.

**N8: WHOOP app guard.** Manifest `<queries><package android:name="com.whoop.android"/></queries>`
(Play listing id, verified 2026-12-11). Kotlin `isPackageInstalled`. Checked at
app open and once a day; banner plus one notification per day while installed.
Text: the official app can update the strap's firmware, and no downgrade is known.

**N7: raw export, automatic.** Edge keeps decoded 1 Hz and R-R rows only
`rawRetentionDays = 5` days behind the data edge
(`lib/compute/derivation_engine.dart`), so a manual export alone loses raw data.
- Export per local day (edge's `day_label.dart`): `onehz.csv`, `rr.csv`,
  `events.csv` from `decoded_onehz`, `decoded_rr`, `events`, read-only.
  Columns: every source column, `ts_ms` (UTC epoch ms) and `ts_local` (ISO 8601
  in the phone's zone). Absent stays empty, never 0.
- Zip `monolith-raw-<from>_<to>.zip` with `manifest.json`: applicationId,
  app version, strap serial and firmware, protocol and analytics SHAs (from
  `pubspec.lock`), `kAlgoVersion`, time zone, per-file row counts and SHA-256,
  and covered seconds per day.
- Runs in an isolate (edge invariant 10). Uses `archive` and `crypto`, which
  edge already depends on; no new Dart packages.
- Automatic: daily, after the first successful drain, export every finished day
  not yet in `mono_export_log` to edge's backup folder (the SAF folder Addy
  picked for backups). Warn when a day is within one day of pruning and
  unexported. Manual export of any range from the settings screen too.
- Test with a fixture database (edge's tests use `sqflite_common_ffi`): row
  counts, hashes, empty-not-zero, DST day length.

**Gate 3**
- CI green; overlay tests cover export manifest and hashes, firmware baseline
  and change detection, and the guard's daily dedupe.
- **device:** a raw export opens in DuckDB with row counts equal to the
  manifest (`SELECT count(*) FROM read_csv_auto('*/onehz.csv')`); the next day's
  automatic export appears in the backup folder; the N8 banner stays hidden
  (the WHOOP app isn't installed). Overlay tests cover the installed case with a
  fake package check, so the WHOOP app never needs to go on the phone.

## Phase 4. One UI background hardening (N5) and the 7-night soak

**Checks** (Kotlin, through `MonolithChannels`):
`PowerManager.isIgnoringBatteryOptimizations` (Unrestricted),
`ActivityManager.isBackgroundRestricted` (API 28+),
`UsageStatsManager.appStandbyBucket` (RESTRICTED is what Samsung's sleeping
lists tend to produce), companion association present, notifications allowed.
Samsung's Sleeping and Deep sleeping lists have no public API, so the screen
explains where they are and deep-links to the app's battery page, falling back
to `ACTION_APPLICATION_DETAILS_SETTINGS`. Verify Samsung component names on the
device (`adb shell dumpsys package com.samsung.android.lool | grep -i battery`)
rather than hard-coding guesses.

**Last-drain warning.** Before writing one, read what edge already does
(`EmptySyncTracker`, `StuckStrapDetector`, its notifications) and extend rather
than duplicate. If nothing covers it: warn when the last successful drain is
more than 6 hours old while the strap is associated. Edge sends
`<applicationId>.SYNC_COMPLETE` from Kotlin after each offload (see
`guides/TASKER_INTEGRATION.md`); a flavour receiver can record the time with no
Dart hook. Show "longest gap in the last 24 h" on the settings screen.

**Soak.** Log each morning in `monolith/docs/SOAK_LOG.md` (template in the
appendix): last drain time, longest gap, phone battery used overnight, strap
battery, standby bucket (`adb shell am get-standby-bucket dev.monolith_v2.strap`).

**Gate 4 (device):** 7 consecutive nights, no gap over 6 hours, no manual app
opens. Checks show green on the settings screen.

## Phase 5. Tasker and KWGT feed (N6)

- A Tasker action plugin, "Monolith: get metrics", on the plain Locale/Tasker
  plugin protocol (ADR 0006: the plugin library would add an always-exported
  foreground service and a permission). Output variables `%mono_recovery`,
  `%mono_strain`, `%mono_sleep_hours`, `%mono_rmssd`, `%mono_rhr`,
  `%mono_strap_battery`, `%mono_last_sync`, `%mono_last_sync_age_min`, each with
  `_status` (`ok` or `absent`) and `_reason`. Absent is an empty value plus a
  reason, never 0.
- Source: edge's widget snapshot (HomeWidget prefs written by
  `lib/widget/widget_service.dart`: `ring_*_value`, `ring_*_why`, `strain`,
  `has_data`), read from Kotlin so it works with the Flutter engine cold. If a
  metric isn't there, `MonolithBootstrap` writes `monolith_metrics.json` after
  each derive by listening to `AppState` (no upstream hook).
- Opt-in: the plugin's activity-alias stays disabled until switched on in
  Monolith settings, so Tasker can't see it otherwise. No implicit broadcast of
  scores, ever (edge's privacy reason for not broadcasting them).
- Kotlin unit tests for the snapshot-to-variables mapping in
  `android/app/src/testMonolith/` (`./gradlew testMonolithReleaseUnitTest`).
- `monolith/docs/KWGT.md`: the Tasker profile (SYNC_COMPLETE event plus a
  30-minute timer), the KWGT "Send variable" steps, and formulas such as
  `$if(br(tasker, mono_recovery_status)=ok, br(tasker, mono_recovery), "—")$`.
  Mark KWGT syntax as checked on device.

**Gate 5 (device):** the KWGT widget updates within a minute of a sync, and with
the strap off overnight it shows "—" and the reason, never 0.

## Phase 6. Keep it alive (N10 and upstream syncs)

**Capture corpus (N10).** Captures are Addy's biometric data. Keep them out of
Monolith-V2 (public): default is a separate private repo
`Monolith-corpus`, checked out in CI with a read-only token secret; replay
tests skip when it's absent, as edge's do for its own capture.
- Capture with OpenStrap/research (MIT, Python, bleak) on a Linux laptop. The
  phone must be disconnected first (the strap takes one central).
- Caution: a `sync` from the laptop ACKs and trims the strap's flash, so that
  window never reaches the phone. Prefer short `live` captures, or check the
  research client for a no-ACK mode before a history capture. Never use
  `--force-optical` casually (it can leave the LED on; `off` or `reboot` fixes),
  and never send dangerous opcodes.
- `test/monolith/corpus_replay_test.dart`: decode through protocol and edge's
  substrate and one-hz pipeline, compare to expected JSON in the corpus repo.

**Monthly upstream sync**
1. Sync Demonad112/Edge with OpenStrap/edge on GitHub ("Sync fork").
2. `bash monolith/scripts/sync-upstream.sh`. Resolve conflicts by keeping edge's
   change and re-applying our hook with its marker, then `--finish`.
3. `make guards analyze test-overlay`; PR title starts `upstream-sync:` so CI runs
   the full suite. Merge with a merge commit.
4. If `kAlgoVersion` moved, expect re-derived days; note it in the PR.
5. **device:** one night on the new build before tagging a release.
Protocol and analytics SHAs move only with edge's pins, never on their own.

**Gate 6:** one full sync cycle with no edits to edge files outside the
allowlist, corpus replay green.

## Later, only if the APK is ever given to anyone

Trademark and AGPL duties start at distribution (ADR 0002):
- Replace every user-visible "OpenStrap"/"Edge" string (about 29 in
  `lib/l10n/app_en.arb` and about 56 Dart literals at the time of writing),
  splash, notification icons and widget previews.
- About screen: "Based on OpenStrap" link, licence, and a link to the exact
  source of the build. Make the repo public at the release tag, keep LICENSE,
  NOTICE and NOTICE.md.

## Risks to the build itself

| Risk | What to do |
| --- | --- |
| Claude Code session blocks Flutter or Android downloads | CI is authoritative; widen the environment's network access if local builds matter |
| Upstream PR squashed or rebased | `check-hooks.sh` fails; re-merge edge with a real merge commit |
| Shallow clone | The sync script unshallows; never push a merge made in a shallow clone |
| Signing key public (ADR 0005) | Install only your own builds; rotate before sharing the APK |
| CI time | Full suite runs only on syncs, weekly and on demand (Actions is free on a public repo, so this can widen) |
| Flutter bumped past 3.41.x | Don't: edge's own CI documents the 3.44 breakage |

## Changes from the spec

- **Upstream model:** edge is merged into Monolith-V2 at the repo root with full
  history, not added as a git subtree (ADR 0001).
- **Overlay tables** live in their own `monolith.db`, not in edge's database (ADR 0004).
- **Pins:** edge pins protocol at `d05b4df` (the spec table listed protocol's
  head `c8f2d79`) and analytics at `e3836c2`. Keep edge's pins.
- **N7** is automatic, because raw rows are pruned after 5 days.
- **N9** uses the 4.0 HELLO firmware build hash, which edge parses but doesn't store.
- **N1** is split: identity and icon now (Phase 1), full string sweep only before distribution.
- **Phase order:** applicationId is fixed before the first install; trim before
  data-safety features; KWGT after the soak.

## Appendix: soak log template

```markdown
| Night | Date | Last drain (local) | Longest gap | Phone batt used | Strap batt | Bucket | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | | | | | | | |
```
