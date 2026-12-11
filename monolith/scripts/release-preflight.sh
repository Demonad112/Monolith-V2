#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# Release preflight (monolith-release.yml). Fails unless:
#  - the tag is vX.Y.Z or vX.Y.Z-rcN,
#  - the tagged commit is on origin/main,
#  - pubspec.yaml's version has a +BUILD (the versionCode the release keeps),
#  - monolith-ci's required checks (guards, analyze-and-overlay-tests, apk)
#    passed on that commit. Waits up to 45 min for them, so a tag pushed right
#    after a merge works.
#   bash monolith/scripts/release-preflight.sh <tag> <sha>    (needs GH_TOKEN, GITHUB_REPOSITORY)
set -euo pipefail
tag=${1:?usage: release-preflight.sh <tag> <sha>}
sha=${2:?usage: release-preflight.sh <tag> <sha>}
repo=${GITHUB_REPOSITORY:?GITHUB_REPOSITORY not set}
required=(guards analyze-and-overlay-tests apk)

[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-rc[0-9]+)?$ ]] ||
  { echo "::error::tag '$tag' is not vX.Y.Z or vX.Y.Z-rcN"; exit 1; }

git fetch -q origin main
git merge-base --is-ancestor "$sha" origin/main ||
  { echo "::error::$sha is not on main; tag a commit on main"; exit 1; }

ver=$(grep -E '^version:' pubspec.yaml | awk '{print $2}')
[[ "$ver" =~ \+[0-9]+$ ]] || { echo "::error::pubspec version '$ver' has no +BUILD suffix"; exit 1; }

deadline=$(( $(date +%s) + 45 * 60 ))
while :; do
  runs=$(gh api "repos/$repo/commits/$sha/check-runs?per_page=100" \
    --jq '.check_runs[] | select(.app.slug=="github-actions") | "\(.name)\t\(.status)\t\(.conclusion)"')
  pending=0; failed=0
  for name in "${required[@]}"; do
    line=$(printf '%s\n' "$runs" | awk -F'\t' -v n="$name" '$1==n' | head -1)
    status=$(printf '%s' "$line" | cut -f2); concl=$(printf '%s' "$line" | cut -f3)
    if [ -z "$line" ] || [ "$status" != completed ]; then pending=1
    elif [ "$concl" != success ]; then echo "::error::CI check '$name' is '$concl' on $sha"; failed=1
    fi
  done
  [ $failed = 1 ] && exit 1
  [ $pending = 0 ] && { echo "CI green on $sha: ${required[*]}"; exit 0; }
  [ "$(date +%s)" -ge "$deadline" ] && { echo "::error::CI checks not finished on $sha after 45 min"; exit 1; }
  echo "Waiting for CI on $sha ..."; sleep 30
done
