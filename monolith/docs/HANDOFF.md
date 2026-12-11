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

## How to work

Don't stop for Addy. Pick sensible defaults, write them into the PR, and keep
going. Device gates are checklists in the PR, not stopping points: merge with
"Create a merge commit" once CI is green and move to the next phase. Addy runs
device checklists when they can; a failure comes back as a fix PR.

## Next prompt (Phase 4)

Phase 3 is on `main` (PR #8); STATE.md lists what exists. The Gate 3 device
checklist is in PR #8 and is Addy's.

> Do Phase 4 (One UI background hardening, N5) from PLAN.md. Read CLAUDE.md,
> STATE.md, AGENTS.md §3 and PLAN.md "Phase 4". Before writing anything, read
> what edge already has (`rg -n 'EmptySyncTracker|StuckStrapDetector' lib`, its
> notifications) and extend rather than duplicate. Add the Kotlin checks to
> `MonolithChannels` (battery optimisation, background restriction, standby
> bucket, companion association, notifications allowed) with deep links to the
> app's battery page, falling back to ACTION_APPLICATION_DETAILS_SETTINGS. The
> last-drain warning reads `last_sync_complete_ms`, which MonolithChannels
> already records on SYNC_COMPLETE, and fires through NotificationCenter.emit
> when the last drain is over 6 hours old while the strap is associated. Show
> the checks and "longest gap in the last 24 h" on the Monolith settings screen.
> Add `monolith/docs/SOAK_LOG.md` from PLAN's appendix. Tests in test/monolith
> (and JVM tests in android/app/src/testMonolith/ where the logic is Kotlin).
> Then make guards analyze test-overlay, push, open a draft PR, get CI green,
> tick STATUS.md, update STATE.md and this file, put the Gate 4 soak checklist
> in the PR, merge with a merge commit and go on to Phase 5.
