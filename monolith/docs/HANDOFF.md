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

CI builds a debug APK on every PR (about 10 minutes, mostly the NDK and
Gradle); the release-signed one only on `main` once the signing secrets exist.
Don't touch the applicationId (`dev.monolith_v2.strap`).

## Next prompt (Phase 2a, once the repo is private)

> Do Phase 2a in Demonad112/Monolith-V2 (personal signing key). Confirm the
> repo is private first; if not, stop. keytool RSA 4096, validity 10000, alias
> monolith, fixed non-secret passwords, committed at
> android/app/monolith-personal.jks; signingConfig "monolith" in
> android/app/monolith.gradle for debug and release; drop the keystore secrets
> and the debug-signed-release guard from monolith-ci.yml and
> monolith-release.yml; CI uploads a signed release APK on every push to main.
> Update CLAUDE.md, PLAN Signing, STATUS, STATE; add ADR 0005.

## Next prompt (Phase 3)

> Do Phase 3 from monolith/docs/PLAN.md (monolith.db, Monolith settings screen
> and banners, platform channel, N9 firmware log/alert, N8 WHOOP app guard, N7
> automatic raw export). Read CLAUDE.md, STATE.md, STATUS.md and AGENTS.md (BLE,
> DB, notifications, isolates) first. Grep edge before writing anything; every
> edge edit is a MONOLITH-HOOK in hooks.allowlist; the gen4 HELLO hook in
> ble_engine.dart is fire-and-forget. Run make guards analyze test-overlay
> before pushing, tick STATUS.md, update STATE.md, one PR with the Gate 3
> device checklist.
