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

## Last session (2026-12-14)

- PR #18: APK permission check now really fails CI (pipefail); the missing
  USE_BIOMETRIC/USE_FINGERPRINT from app lock are pinned; release creates and
  verifies its tag after the APK checks; app-lock prompt says Monolith.
- `upstream-sync: edge e579b80` (0.14.0+86, 86 commits, kAlgoVersion
  unchanged, clean). Details in STATE.md.
- PR #19 merged (sync). Then edge 0.14's one-time alarms, habit reminders
  and per-dose "Remind me" were hidden in the flavour until the soak passes
  (`MonolithFeature.reminders014`, STATE.md).
- Voice cues label tweak from #17 was not taken (edge UX; offer it to
  Demonad112/Edge if Addy wants it).

## 2026-12-15

- PR #20 (reminders014) merged, then reverted in PR #21 at Addy's call (gates
  skipped). PRs #12 and #17 closed. Upstream was 1
  commit ahead, so the sync waits for mid-January. STATUS Phase 0/1 CI boxes
  ticked (verified earlier, see STATE.md). Nothing else is open for Claude
  Code: the remaining boxes are device gates and Addy's corpus setup.

## 2026-12-16

- Addy's real noop backup imported clean through edge's importer in a local
  test (STATE.md "noop backup import checked"). Docs-only PR. Upstream still
  at `415e32b` (1 commit past `e579b80`), so no sync yet.
- Later run, same day: no open issues/PRs or device-gate notes from Addy;
  OpenStrap/edge still `415e32b`. Nothing to do.

## Next prompt

Phases 0 to 6 are on `main`; STATE.md lists what exists. Device gates 1 to 6
are Addy's (checklists in the phase PRs, KWGT.md, CORPUS.md, SOAK_LOG.md).

> First: any fix PRs or failed device-gate notes from Addy? Handle those
> first (check open issues/PRs on Demonad112/Monolith-V2). Then, if it's been
> about a month since 2026-12-14, do the monthly upstream sync (PLAN.md
> Phase 6): `make sync-dry`, then `bash monolith/scripts/sync-upstream.sh
> --no-branch --url https://github.com/OpenStrap/edge.git` on the session
> branch (the proxy refuses `merge-upstream` on the fork), resolve conflicts
> by keeping edge's change and re-applying our hook with its marker,
> `make guards analyze test-overlay` (+ `TZ=America/Edmonton`), run edge's
> full suite locally (`flutter test --concurrency=$(nproc)`, ~20-30 min), open
> `upstream-sync: edge <sha>`, note any kAlgoVersion move, merge with "Create
> a merge commit". Update STATE.md, STATUS.md and this file.
