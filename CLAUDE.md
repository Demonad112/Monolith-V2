# CLAUDE.md: Monolith-V2

Project rules only. Style and behaviour rules live in the user's global CLAUDE.md.

## What this repo is

Monolith: a personal WHOOP 4.0 app for Android (Samsung Galaxy S23 Ultra), built
on OpenStrap edge (Flutter, AGPL-3.0). Edge is merged in at the repo root with
full history; our work is a thin overlay plus a few marked hooks into edge
files. Upstream path: OpenStrap/edge → github.com/Demonad112/Edge (fork) → this repo.

Start every session with `monolith/docs/HANDOFF.md` (setup, how to work, the
next prompt), then `monolith/docs/STATE.md` (what exists, what's in flight, what's next).

- Plan: `monolith/docs/PLAN.md`. Progress: `monolith/docs/STATUS.md` (tick it in every PR).
- Every PR updates `STATE.md`, and `HANDOFF.md`'s next prompt if the next step changed.
- Release and install (tag → GitHub Release → Obtainium): `monolith/docs/RELEASE.md`.
- Spec: `monolith/docs/SPEC.md`. Decisions: `monolith/docs/adr/`.
- Edge's own reviewer guide: `AGENTS.md`. Read it before touching BLE, DB, compute or notifications.

## Where code goes

| Path | Owner | Rule |
| --- | --- | --- |
| `lib/monolith/`, `test/monolith/` | us | All overlay Dart code and its tests |
| `android/app/src/monolith/`, `android/app/src/testMonolith/` | us | Flavour Kotlin, manifest, res, JVM tests |
| `android/app/monolith.gradle` | us | Flavour, applicationId, overlay Gradle deps (Groovy) |
| `monolith/` | us | Docs, scripts, allowlist, `UPSTREAM`, feature flags |
| `.github/workflows/monolith-*.yml`, `Makefile`, `CLAUDE.md`, `README.md`, `.claude/` | us | |
| Everything else | edge | Don't edit, except as a hook (below) |

**Hooks.** An edit to an edge file is allowed only as a hook: as small as
possible (ideally one line calling into `lib/monolith/`), marked with a comment
`MONOLITH-HOOK(<feature id>): <why>`, and listed with a reason in
`monolith/hooks.allowlist` in the same commit. `monolith/scripts/check-hooks.sh`
enforces this in CI. A bug in edge's own code is fixed in Demonad112/Edge (and
offered upstream if Addy wants), then synced in; never patched here.

Overlay code calls edge's public APIs and reads edge's tables; it never changes
edge's schema. Overlay tables live in `monolith.db` (ADR 0004). Overlay Dart code
uses only packages edge already depends on; a new package needs an ADR, and
`pubspec.yaml` is only changed by `monolith/scripts/apply-no-firebase.sh`.

## Edge invariants that bind overlay code

From `AGENTS.md` §3. Breaking one is a P0 bug.
- Never fabricate a metric: absent is null, empty or "—", never 0 or a fallback.
- Commit before ACK in the history drain; never touch that ordering.
- One notification emitter: `NotificationCenter.emit`, with a fired-once key.
- Heavy work (exports, scans over `decoded_*`) runs in an isolate, never on the UI isolate.
- Day labels are local: `todayLabel()`/`dayLabelOf()` from `lib/data/day_label.dart`. Days aren't always 86 400 s.
- Live high-rate streams are never persisted. Dangerous opcodes (force-trim,
  reboot, power-cycle, firmware load) are never sent.
- Hooks in `ble_engine.dart` are fire-and-forget: no await, no throw.
- Protocol and analytics stay pinned to the SHAs edge pins. Change them only via
  an upstream sync. Never commit `pubspec_overrides.yaml`.

## Build and test

Flutter **3.41.6** exactly (3.44 breaks edge), JDK 17, minSdk 26. Every
Android build uses `--flavor monolith`.

```bash
bash monolith/scripts/setup-toolchain.sh     # Flutter; add --android for APK builds
make get            # flutter pub get
make guards         # hook, licence and sibling-pin guards
make analyze        # flutter analyze
make test-overlay   # flutter test test/monolith
make test           # edge's full suite locally (slow; CI shards it)
make apk            # release APK, signed with the committed personal key (ADR 0005)
make install        # adb install -r the newest APK
make sync           # monthly upstream merge (see PLAN Phase 6)
```

Run `make guards analyze test-overlay` before every push. CI jobs that must be
green before a merge: `guards`, `analyze-and-overlay-tests`, `apk` (the apk job
also runs the flavour's JVM tests). CI also runs the
overlay tests under `TZ=America/Edmonton`, because the DST tests skip in UTC;
run them that way locally when you touch day boundaries. CI runs edge's full
suite only on `upstream-sync` PRs, weekly, and on demand.

Overlay tests use `sqflite_common_ffi` and the `@visibleForTesting` seams in
the code (`MonolithDb.debugFactory/debugPath`, `FirmwareWatch.notify`,
`WhoopGuard.isInstalled/notify`, `RawExporter.source/publish/meta/staging`);
`test/monolith/support.dart` points `monolith.db` at a temp file.

## Git

- Upstream merges are merge commits. Never squash or rebase a branch that
  contains an edge merge, and never rebase `main`. PRs titled `upstream-sync: ...`
  must be merged with "Create a merge commit".
- Phase PRs are merged by Claude Code with "Create a merge commit" as soon as CI
  is green and the PR's own checklist is done; don't wait for a review.
- `monolith/UPSTREAM` is written only by `sync-upstream.sh`.
- Don't commit build output, `key.properties`, `google-services.json` or
  anything from `corpus/`. The one keystore allowed is
  `android/app/monolith-personal.jks` (personal key, committed on purpose, ADR
  0005; `.gitignore` ignores `*.jks`, so it is tracked with `git add -f`). No
  other keys, passwords or tokens.
- The repo is public. Nothing personal goes in it: no biometric data, logs from
  the phone, exports, MAC addresses or serials.

## Licence and branding

- The whole repo is AGPL-3.0. New source files start with
  `// SPDX-License-Identifier: AGPL-3.0-only` (or `#`/`<!-- -->` equivalents).
  Keep LICENSE, NOTICE, NOTICE.md and edge's headers.
- noop (ryanbr/noop) is PolyForm Noncommercial: never copy its code. Facts from
  its docs may be re-implemented, with a comment
  `// Source: noop docs/<file> (facts only, re-implemented).`
- OpenStrap/research is MIT: code may be copied with its notice.
- No OpenStrap logo or icon in the flavour (OpenStrap/icons has no licence).
  New branding never contains "OpenStrap". "Based on OpenStrap" is fine.
- `monolith/scripts/check-licence.sh` enforces the mechanical parts.

## Privacy

Overlay code makes no network calls and adds no telemetry. Scores never leave
the app in an implicit broadcast; the Tasker plugin (N6) is opt-in and returns
values only to its caller. Biometric captures never go into this repo.

## Device testing

- Target: Galaxy S23 Ultra, current One UI, WHOOP 4.0 on its current firmware.
- Never install the official WHOOP app or let the strap connect to it: it can
  push firmware with no known downgrade.
- No emulator can test BLE or background behaviour. Any change to BLE,
  background, sync or alerts needs a real overnight drain before release.
- Package: `dev.monolith_v2.strap` (set in Phase 1). Never change the applicationId
  or the release key after the first install: `allowBackup=false`, so a reinstall
  loses the database unless it was exported.
- Useful: `adb logcat | grep -iE "flutter|edge|monolith"`,
  `adb shell am get-standby-bucket dev.monolith_v2.strap`,
  `adb shell dumpsys deviceidle whitelist | grep monolith`.
- Claude Code can't reach the phone. At a device gate, write the exact checklist
  into the PR, merge once CI is green, and carry on with the next phase; don't
  wait for the device result. Addy runs the checklist when they can, and anything
  that fails comes back as a fix PR.

## Cloud sessions

- The "Monolith V2" environment has JDK 17, Flutter 3.41.6 and the Android SDK/NDK;
  a Gradle init script serves Maven Central from Google's mirror (Central
  returns 429 here). Local release builds work. Details: STATE.md.
- GitHub is `gh api` REST only; the branch-protection API is refused. Settings
  Claude can't change go to Addy as one exact command.
- After three failed attempts at the same step, stop and ask the coordinator.
