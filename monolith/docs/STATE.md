<!-- SPDX-License-Identifier: AGPL-3.0-only -->
# Where Monolith stands

Last updated 2026-12-11 (end of Phase 1). Tick-box progress lives in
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
- **No release-signed APK yet**: it needs the signing secrets (step 2 below).
- **Edge's full test suite** first ran on `main` on 2026-12-11: 2,166 passed,
  4 skipped, 1 failed. The failure was ours: `test/release_prerelease_tag_policy_test.dart`
  reads `.github/workflows/build.yml`, which Phase 0 had deleted. PR #4 keeps
  that file with its tag trigger replaced by `workflow_dispatch`. Confirm with
  the next full run.

## Next, in order

1. Get edge's full suite green on `main` after PR #4 (one manual monolith-ci
   run with "full suite"). Any failure that also fails on Demonad112/Edge is
   upstream's, not ours.
2. **Addy:** create the release keystore and the four repo secrets
   (`MONOLITH_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`,
   `ANDROID_KEY_PASSWORD`); see PLAN.md "Signing". Two offline copies of the `.jks`.
   Make it on your own machine, not in a cloud session.
3. **Addy, device (Gate 1):** install the release-signed APK from the next `main`
   build, onboard, pair the WHOOP 4.0, accept the companion prompt, battery
   Unrestricted. After one night: overnight drain landed without opening the
   app; Today shows sleep and HRV. Tick the device box in STATUS.md.
4. **Claude Code:** Phase 2 (N2 4.0-only pairing, N3 no Firebase, N4 permission
   trim). The code can start while step 3's night runs; don't release it until
   Gate 1 passed. Prompt is in `HANDOFF.md`.

## Decisions in force

- Upstream is merged, never subtree'd or squashed (ADR 0001). PRs titled
  `upstream-sync:` merge with "Create a merge commit".
- Overlay tables go in `monolith.db`, never in edge's schema (ADR 0004).
- Local only, personal use, no telemetry (ADR 0003, 0002).
- applicationId `dev.monolith_v2.strap` is final once installed.
