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

## Next prompt (Phase 5)

Phase 4 is on `main`; STATE.md lists what exists. Gate 4 (7-night soak,
`monolith/docs/SOAK_LOG.md`) is Addy's.

> Do Phase 5 (Tasker/KWGT feed, N6) from PLAN.md. Read CLAUDE.md, STATE.md,
> AGENTS.md §3 and PLAN.md "Phase 5". Check the current Tasker Plugin Library
> version on Maven Central before adding it in `monolith.gradle` (a new Gradle
> dependency is flavour-only; a new Dart package needs an ADR). Values come from
> edge's widget snapshot read in Kotlin; absent is an empty value plus a reason,
> never 0. `%mono_last_sync` can read `drain_history_ms` / `last_sync_complete_ms`
> from the `monolith` prefs (Phase 4). Opt-in, returns values only to its caller,
> no implicit broadcast. JVM tests in android/app/src/testMonolith/ (wire the
> source set in monolith.gradle), `monolith/docs/KWGT.md`. Then make guards
> analyze test-overlay, draft PR, CI green, tick STATUS.md, update STATE.md and
> this file, Gate 5 checklist in the PR, merge with a merge commit.
