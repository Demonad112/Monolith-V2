<!-- SPDX-License-Identifier: AGPL-3.0-only -->
# Where Monolith stands

Last updated 2026-12-11. Phases 0-4 are on `main`; Phase 5 (PR #10), release
tooling (PR #11), crash log and Phase 6 are in flight. Tick boxes live in
`STATUS.md`; this file says what is true now and what comes next. Keep it short:
the code and the PRs hold the detail.

## On main

| Phase | PR (merge commit) | What it added |
| --- | --- | --- |
| 0 Bootstrap | #1 (`65ec4d2`), #3, #4 | Edge `06a0335` (v0.13.0+83) merged at the root with full history; `monolith/UPSTREAM`; guards, CI, docs, ADRs. Edge's `build.yml` kept (its tests read it), tag trigger off. |
| 1 Flavour | #2 | `monolith` flavour, applicationId **`dev.monolith_v2.strap`** (final), label "Monolith", placeholder icon, `MonolithBootstrap.init()`. |
| 2 Trim (N2-N4) | #5 (`acc70bc`) | WHOOP 4.0-only pairing lists (`config.dart visibleBands()`); no Firebase (`apply-no-firebase.sh`); permissions pinned in `monolith/expected-permissions.txt` (50). |
| 2a Key | #6 (`99e44ae`) | Personal release key committed (`android/app/monolith-personal.jks`, ADR 0005). CI builds a signed release APK on every run; no repo secrets. |
| 3 Data safety (N7-N9) | #8 (`0964c86`) | `monolith.db` (ADR 0004); N9 firmware watch (gen4 HELLO hook); N8 WHOOP app guard; N7 raw export (auto per finished day + manual range, CSV + SHA-256 + manifest, in an isolate); Settings > Monolith; Today banners. |
| 4 Background (N5) | #9 (`ffb5c41`) | One UI checks (battery opt, restriction, standby bucket, CDM association, notifications) with fix links; drain watch (stale > 6 h, longest gap in 24 h); `SOAK_LOG.md`. |

Facts a new session needs that aren't obvious from the code:
- Kotlin lives in edge's package (`android/app/src/monolith/kotlin/wtf/openstrap/openstrap_edge/`)
  so the `EdgeApplication` hook is one line. `MonolithChannels.kt` registers a
  `RECEIVER_NOT_EXPORTED` SYNC_COMPLETE receiver that stores
  `last_sync_complete_ms` and the last 400 drain times (`drain_history_ms`) in
  the `monolith` prefs.
- A "drain" is edge's SYNC_COMPLETE. Our 6 h stale check sits on top of edge's
  own `checkSyncStaleness` (12 h / 48 h on the record frontier), which is untouched.
- Automatic export skips an empty finished day without logging it, so late rows
  still export; a manual range writes header-only CSVs for empty days.
- Samsung's Sleeping / Deep sleeping lists have no API: that check is a manual row.
- Overlay tests in `test/monolith/` (2 DST tests skip in UTC; CI reruns them
  under `TZ=America/Edmonton`). Edge's full suite last ran green on `main` after PR #4
  (run 48730651096, 6 shards).

## In flight

- **PR #10, Phase 5 (N6):** opt-in Tasker action "Monolith: get metrics" on the
  plain plugin protocol (ADR 0006, no library), `MetricsFeed.kt` + JVM tests
  (`testMonolithReleaseUnitTest` in the apk job), `monolith/docs/KWGT.md`.
- **PR #11, release tooling:** tag `vX.Y.Z` on `main` → `monolith-release.yml`
  publishes a signed `monolith-<ver>-arm64.apk` + `.sha256` as a GitHub Release
  (Obtainium tracks it). `monolith/docs/RELEASE.md` (Obtainium, branch
  protection one-liner), `soak-pull.sh`/`.ps1`, `make soak-pull NIGHT=n`.
- **Crash log export** (local, opt-in; writes the diag folder `soak-pull` reads).
- **Phase 6 (N10):** corpus replay test (skips when the private corpus is absent)
  and the monthly upstream sync.
- **Branch protection on `main`:** the cloud proxy refuses the protection API;
  Addy applies it with the command in `RELEASE.md`.

## Next, in order

1. **Claude Code:** once the in-flight PRs merge, cut the first release
   (prompt in `HANDOFF.md`).
2. **Addy, on the phone** with the release APK (install via Obtainium):
   Gate 1 pairing + first overnight drain; Gate 2 4.0-only list; Gate 3 export
   row counts + next-day auto export (PR #8); Gate 4 7-night soak
   (`SOAK_LOG.md`, `make soak-pull`); Gate 5 Tasker/KWGT (PR #10). A failure
   comes back as a fix PR.

## Cloud session environment

- Environment "Monolith V2": JDK 17, Flutter 3.41.6 at `/root/flutter`,
  `ANDROID_HOME=/opt/android-sdk` (SDK 36, NDK 28.2.13676358), and a Gradle init
  script that serves Maven Central from Google's GCS mirror (Maven Central
  returns 429 here). Local `flutter build apk --flavor monolith --release`
  works (about 9 min cold, 2 warm).
- GitHub: `gh api` REST only. Writes to branch protection are refused.
- `make guards` warns that protocol (`d05b4df`) and analytics (`e3836c2`) lag
  their mains. Expected: they move only with edge's pins at an upstream sync.

## Decisions in force

- Upstream is merged, never subtree'd or squashed (ADR 0001).
- Overlay tables in `monolith.db`, never edge's schema (ADR 0004).
- Local only, personal use, no telemetry (ADR 0002, 0003).
- Personal key committed; rotate before sharing the APK (ADR 0005).
- applicationId `dev.monolith_v2.strap` and the key never change after install.
