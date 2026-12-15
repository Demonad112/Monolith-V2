<!-- SPDX-License-Identifier: AGPL-3.0-only -->
# Releases, install, and the guard on `main`

## Install on the phone (Obtainium, one tap per update)

Obtainium (F-Droid or its GitHub releases) tracks this repo's GitHub Releases
and installs each new APK over the last one.

1. On the S23 Ultra, open this link with Obtainium installed:
   `obtainium://add/https://github.com/Demonad112/Monolith-V2`
   (or in Obtainium: Add app, paste `https://github.com/Demonad112/Monolith-V2`).
2. Leave "Include prereleases" off. `-rc` tags are prereleases and stay out of
   Obtainium unless you turn it on.
3. Each release has one APK, `monolith-<version>-arm64.apk`, so no APK filter
   is needed. If one is ever asked for: `^monolith-.*-arm64\.apk$`.
4. Tap Install. Android shows the normal "update app" prompt.

Rules that keep the database safe (`allowBackup=false`):
- **Never uninstall** to update. Every build (release or CI artifact) is
  signed with the same personal key (ADR 0005) and keeps edge's versionCode,
  so each one installs over the other.
- The first install over a build from before Phase 2a (debug-signed) needs one
  uninstall. Export first (Settings > Monolith > Raw export).

Manual path, no Obtainium: open the release page on the phone, download the
`.apk`, open it. Check the SHA-256 against the `.sha256` asset or the notes.

## Cutting a release (Claude Code or Addy)

1. Merge the work to `main`; CI on `main` must go green.
2. Start the release, either way:
   - **One tap:** Actions > monolith-release > Run workflow, version `1.0.0`.
     It builds `main`'s HEAD and creates the tag after APK verification. If
     the tag appears during the build, the workflow stops. Claude Code cloud
     sessions can't push tags (the GitHub proxy refuses them), so a thread
     asks Addy to tap this.
   - **From a terminal:**
   ```bash
   git tag -a v1.0.0 -m "Monolith 1.0.0" origin/main && git push origin v1.0.0
   ```
   Use `vX.Y.Z` for releases, `vX.Y.Z-rcN` for a prerelease.
3. `monolith-release.yml` then:
   - refuses a tag that isn't on `main` or isn't `vX.Y.Z[-rcN]`;
   - waits (up to 45 min) for `guards`, `analyze-and-overlay-tests` and `apk`
     to pass on that commit, and stops if any failed;
   - builds with `--build-name=<tag without v>` and pubspec's build number as
     versionCode, checks applicationId, versionName and the signer, runs the
     permission/Firebase report;
   - verifies the remote tag points to the built commit, then
     publishes `monolith-<version>-arm64.apk` + `.sha256` with notes that list
     both hashes and the signing cert.

pubspec.yaml is not edited for a release (only `apply-no-firebase.sh` edits it).
versionName in the app is the tag; versionCode moves only with upstream syncs.

## Guard on `main` (branch protection)

Threads merge their own PRs once CI is green, so `main` requires green CI and
nothing else. Settings > Branches > Add classic branch protection rule
(https://github.com/Demonad112/Monolith-V2/settings/branches), pattern `main`:

| Setting | Value | Why |
| --- | --- | --- |
| Require a pull request before merging | off | No human review: threads merge their own green PRs |
| Require status checks to pass | on | |
| Required checks | `guards`, `analyze-and-overlay-tests`, `apk` (source: GitHub Actions) | The checks every PR runs; `upstream-suite` and `soak` are skipped on normal PRs |
| Require branches to be up to date | off | Parallel threads would have to re-run CI after every merge |
| Do not allow bypassing the above settings | on | Otherwise an admin token (the one Claude uses) can merge red |
| Allow force pushes / deletions | off | `main` is never rebased (CLAUDE.md) |
| Require linear history | off | Upstream syncs and phase PRs are merge commits |

Same thing from a terminal signed in as the repo owner:

```bash
gh api -X PUT repos/Demonad112/Monolith-V2/branches/main/protection --input - <<'EOF'
{"required_status_checks":{"strict":false,"checks":[
  {"context":"guards","app_id":15368},
  {"context":"analyze-and-overlay-tests","app_id":15368},
  {"context":"apk","app_id":15368}]},
 "enforce_admins":true,"required_pull_request_reviews":null,"restrictions":null,
 "required_linear_history":false,"allow_force_pushes":false,"allow_deletions":false}
EOF
```

If a job in `monolith-ci.yml` is renamed, update the required checks in the
same PR or every later PR will wait forever on the old name.

## Phone setup from scratch (no local clone kept)

Installs the latest release over USB (fetches adb if missing), refuses if the
official WHOOP app is present, grants runtime permissions, whitelists Monolith
from Doze and background limits, then deletes everything it downloaded.

Windows (PowerShell):

    git clone --depth 1 https://github.com/Demonad112/Monolith-V2 $env:TEMP\mono; powershell -ExecutionPolicy Bypass -File $env:TEMP\mono\monolith\scripts\phone-setup.ps1; Remove-Item -Recurse -Force $env:TEMP\mono

macOS/Linux:

    d=$(mktemp -d) && git clone --depth 1 https://github.com/Demonad112/Monolith-V2 "$d" && bash "$d/monolith/scripts/phone-setup.sh"; rm -rf "$d"
