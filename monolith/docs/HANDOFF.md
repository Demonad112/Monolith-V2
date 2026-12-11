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
pub.dev, but not dl.google.com, so APKs come from CI.

CI builds a debug APK on every PR (about 10 minutes, mostly the NDK and
Gradle); the release-signed one only on `main` once the signing secrets exist.
Don't touch the applicationId (`dev.monolith_v2.strap`).

## Next prompt (Phase 2)

> Do Phase 2 from monolith/docs/PLAN.md (N2 4.0-only pairing list, N3 no
> Firebase, N4 permission trim). Read CLAUDE.md, monolith/docs/STATE.md and
> STATUS.md first. Grep edge before writing anything; every edge edit is a
> MONOLITH-HOOK listed in hooks.allowlist. Run make guards analyze test-overlay
> before pushing, tick STATUS.md, update STATE.md, open one PR, and put the
> device checklist for Gate 2 in its description.
