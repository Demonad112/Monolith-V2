<!-- SPDX-License-Identifier: AGPL-3.0-only -->
# Where Monolith stands

Last updated 2026-12-11 (Phase 2 PR #5 open; Phase 2a PR stacked on it). Tick-box progress lives in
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

## Phase 2 (branch `claude/adoring-clarke-pwor5l`, one PR)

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

Stacked on Phase 2 (PR #5); merge that first. Addy decided to commit the key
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
  that file with its tag trigger replaced by `workflow_dispatch`. Confirm with
  the next full run.

## Next, in order

1. Merge PR #5 (Phase 2), then the Phase 2a PR.
2. **Addy, device (Gates 1 and 2 together):** install the signed release APK
   from `main`'s CI artifact; checklist in the Phase 2 PR.
3. **Claude Code:** Phase 3 (data safety: `monolith.db`, settings screen, N9, N8, N7).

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
