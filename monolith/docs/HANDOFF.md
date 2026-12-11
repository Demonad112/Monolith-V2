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

## Next prompt (monthly upstream sync)

Phases 0 to 6 are on `main`; STATE.md lists what exists. Device gates 1 to 6
are Addy's (checklists in the phase PRs, KWGT.md, CORPUS.md, SOAK_LOG.md).

> Do the monthly upstream sync (PLAN.md Phase 6). `make sync-dry` first to see
> what's coming from OpenStrap/edge. Then sync the fork
> (`gh api -X POST repos/Demonad112/Edge/merge-upstream -f branch=main`),
> `make sync`, resolve any conflict by keeping edge's change and re-applying our
> hook with its marker, `make guards analyze test-overlay`, open a PR titled
> `upstream-sync: edge <sha>` so CI runs the full suite, note any kAlgoVersion
> move, and merge with "Create a merge commit". Update STATE.md and this file.
