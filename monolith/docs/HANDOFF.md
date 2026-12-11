<!-- SPDX-License-Identifier: AGPL-3.0-only -->
# Handoff for the next Claude Code session

Read in this order: `CLAUDE.md`, `monolith/docs/STATE.md` (where things are),
`monolith/docs/STATUS.md` (boxes), then the phase in `monolith/docs/PLAN.md`.

## Session setup

```bash
bash monolith/scripts/setup-toolchain.sh   # Flutter 3.41.6; add --android only if dl.google.com is reachable
export PATH="$HOME/flutter/bin:$PATH"
make get guards analyze test-overlay
```

The last cloud session could reach github.com, storage.googleapis.com and
pub.dev, and dl.google.com (environment now unrestricted). Local APK builds work; see STATE.md "Build environment".

CI builds a release APK signed with the committed personal key (ADR 0005) on
every run (about 10 minutes, mostly the NDK and Gradle).
Don't touch the applicationId (`dev.monolith_v2.strap`).

## Next prompt (finish Phase 3)

Phase 3 code is on `claude/phase-3-data-safety` (draft PR); STATE.md lists
what exists. Flutter here came from `setup-toolchain.sh` (no Android SDK, so
Kotlin compiles only in CI).

> Finish Phase 3 on claude/phase-3-data-safety. Read CLAUDE.md, STATE.md
> ("Phase 3"), AGENTS.md §3. Write test/monolith tests with sqflite_common_ffi
> and test seams already in the code (MonolithDb.debugFactory/debugPath,
> FirmwareWatch.notify, WhoopGuard.isInstalled/notify,
> RawExporter.source/publish/meta/staging): monolith.db ladder; firmware
> baseline, unchanged, change, restore and acknowledge; guard notifies once per
> day and not when absent; export row counts, per-file and zip SHA-256,
> empty-not-zero cells, events ts_ms from ts seconds, DST day length (skip
> unless TZ has DST); build_info.dart SHAs equal pubspec.lock resolved-refs.
> Then make guards analyze test-overlay, push, get CI green (Kotlin compile,
> apk-report permissions unchanged), tick STATUS.md Phase 3 boxes, update
> STATE.md, put the Gate 3 device checklist in the PR.

Open questions for review: auto export skips days with zero rows (nothing
logged, re-checked each pass); manual export of a range writes empty CSVs for
empty days inside it.
