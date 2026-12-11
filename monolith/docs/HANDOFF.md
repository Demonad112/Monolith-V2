<!-- SPDX-License-Identifier: AGPL-3.0-only -->
# Handoff for the next Claude Code session

Read in this order: `CLAUDE.md`, `monolith/docs/STATE.md` (what exists, what's
next), `monolith/docs/STATUS.md` (boxes), then the relevant part of
`monolith/docs/PLAN.md`. Read edge's `AGENTS.md` §3 before touching BLE, DB,
compute or notifications.

## Session setup

```bash
bash monolith/scripts/setup-toolchain.sh   # no-op if the environment already has Flutter 3.41.6
export PATH="$HOME/flutter/bin:/root/flutter/bin:$PATH"
make get guards analyze test-overlay
```

The cloud environment can build the APK locally; CI also builds a signed
release APK on every run (about 10 min). GitHub access is `gh api` (REST) only.

## How to work

- Don't stop for Addy. Pick a sensible default, write it in the PR, keep going.
- Every PR: tick `STATUS.md`, update `STATE.md`, and rewrite the prompt below if
  the next step changed.
- Merge your own PR with "Create a merge commit" once CI is green and its own
  checklist is done. Device gates are checklists in the PR, not stopping points.
- After three failed attempts at the same thing, ask the coordinator; don't loop.

## Next prompt (first release)

> Cut Monolith's first release. Read CLAUDE.md, STATE.md, STATUS.md and
> `monolith/docs/RELEASE.md`. Confirm `main` is green on all monolith-ci jobs
> and that Phase 5, the release tooling, the crash log and Phase 6 are merged
> (STATE.md "In flight" should be empty; if not, finish or merge what's left).
> Tag `v1.0.0` on `main`'s head and push the tag; watch `monolith-release.yml`
> until it publishes `monolith-1.0.0-arm64.apk` and its `.sha256`. Check the
> release notes carry the APK hash and the signing cert, and that the
> applicationId is `dev.monolith_v2.strap`. Then write one combined device
> checklist for Gates 1-5 (from STATUS.md and PRs #5, #8, #9, #10) into
> `monolith/docs/GATES.md`, starting with "install via Obtainium", update
> STATE.md and this file, PR, CI green, merge with a merge commit.
