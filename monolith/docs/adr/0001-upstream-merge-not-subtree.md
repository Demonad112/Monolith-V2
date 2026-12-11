# ADR 0001: Merge edge at the repo root with full history, not a git subtree

Status: accepted, 2026-12-11

## Context
Monolith is a downstream of OpenStrap edge that must keep taking upstream fixes
(about 2,900 commits in two months). The first proposal was a git subtree of the
Demonad112/Edge fork inside Monolith-V2.

## Decision
Merge edge's history into Monolith-V2 at the root (`git merge
--allow-unrelated-histories`, then a normal `git merge` per sync), via
`monolith/scripts/sync-upstream.sh`. Overlay code lives in its own folders and
reaches edge through a short, CI-enforced list of hooks.

## Why not a subtree
- A Flutter app is one package: overlay Dart code has to sit inside `lib/`, and
  flavour Kotlin inside `android/app/src/`. A subtree prefix (`edge/`) would
  isolate nothing; we'd still edit inside it.
- `git subtree --squash` drops upstream history, which makes conflicts harder to
  understand and `git bisect` across upstream changes impossible. Without
  `--squash` it is the same history as a root merge, plus an extra folder level
  and tooling that edge's scripts and AGENTS.md paths don't expect.
- A root merge keeps edge's paths, CI scripts and docs working as written.

## Consequences
- Every upstream merge must land as a merge commit (never squash or rebase).
  `check-hooks.sh` fails if the recorded upstream commit isn't an ancestor of HEAD.
- `monolith/UPSTREAM` records the last merged edge commit; the hook guard diffs
  against it without network access.
- Edge files we don't want (its workflows, FUNDING.yml) are removed by the sync
  script on every merge; README.md always resolves to ours.
- Demonad112/Edge stays a clean mirror of OpenStrap/edge and the place for any
  fix worth offering upstream.
