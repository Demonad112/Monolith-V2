#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# Merge upstream edge (via the Demonad112/Edge fork) into Monolith-V2, keeping
# full history so later merges have a real merge base.
#
#   bash monolith/scripts/sync-upstream.sh --initial   # Phase 0: first import
#   bash monolith/scripts/sync-upstream.sh             # routine monthly sync
#   bash monolith/scripts/sync-upstream.sh --finish    # after resolving conflicts by hand
#   bash monolith/scripts/sync-upstream.sh --dry-run   # merge in a throwaway worktree, report, discard
#
# Options: --url <git url> (default: monolith/UPSTREAM url), --ref <branch> (default main),
#          --no-branch (merge on the current branch instead of upstream-sync/<date>-<sha>).
#
# Exit 0 = merged and committed, 2 = conflicts left to resolve (merge in progress),
# 1 = error. Never pushes. The PR that carries this merge MUST be merged with a
# merge commit: a squash or rebase drops the upstream parent and breaks every
# later sync and the hook guard.
set -euo pipefail

UPSTREAM_FILE=monolith/UPSTREAM
mode=sync; ref=main; url=""; new_branch=1
while [ $# -gt 0 ]; do
  case "$1" in
    --initial) mode=initial ;;
    --finish)  mode=finish ;;
    --dry-run) mode=dry ;;
    --url)     url=$2; shift ;;
    --ref)     ref=$2; shift ;;
    --no-branch) new_branch=0 ;;
    *) echo "unknown option $1" >&2; exit 1 ;;
  esac
  shift
done

[ -f "$UPSTREAM_FILE" ] || { echo "Run from the Monolith-V2 repo root (missing $UPSTREAM_FILE)." >&2; exit 1; }
[ -n "$url" ] || url=$(sed -n 's/^url=//p' "$UPSTREAM_FILE" | head -1)
[ -n "$url" ] || url=https://github.com/Demonad112/Edge.git

# Paths edge ships that this repo removes (see hooks.allowlist), plus any
# upstream workflow that is not ours (except build.yml, kept for edge's tests).
REMOVED=(.github/FUNDING.yml)

remove_upstream_only() {
  for p in "${REMOVED[@]}"; do
    if [ -e "$p" ] || git ls-files --error-unmatch "$p" >/dev/null 2>&1 || git ls-files -u -- "$p" | grep -q .; then
      git rm -q -f --ignore-unmatch -- "$p" 2>/dev/null || true; rm -f -- "$p"
    fi
  done
  for f in $(git ls-files -- '.github/workflows/*' ; git ls-files -u -- '.github/workflows/*' | awk '{print $4}'); do
    # build.yml stays (edge's tests read it), with its tag trigger hooked off.
    case "$(basename "$f")" in monolith-*|build.yml) ;; *) git rm -q -f --ignore-unmatch -- "$f" 2>/dev/null || true; rm -f -- "$f" ;; esac
  done
}

# N3 (no Firebase), once Phase 2 has created monolith/features/no-firebase.
reapply_no_firebase() {
  [ -f monolith/features/no-firebase ] || return 0
  bash monolith/scripts/apply-no-firebase.sh
}

write_upstream_file() {
  local sha=$1
  cat > "$UPSTREAM_FILE" <<EOT
# Written by monolith/scripts/sync-upstream.sh. Do not edit by hand.
# The upstream (edge) commit last merged into this repo; check-hooks.sh diffs against it.
sha=$sha
url=$url
merged_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)
EOT
  git add "$UPSTREAM_FILE"
}

finish() {
  local target=$1
  local left
  left=$(git diff --name-only --diff-filter=U || true)
  if [ -n "$left" ]; then
    echo "Conflicts still to resolve:"; echo "$left"
    echo "Resolve them (keep upstream's change, re-apply our hook with its MONOLITH-HOOK marker), git add, then: bash monolith/scripts/sync-upstream.sh --finish"
    exit 2
  fi
  [ ! -e pubspec_overrides.yaml ] || { echo "pubspec_overrides.yaml present: delete or move it before syncing." >&2; exit 1; }
  if command -v flutter >/dev/null 2>&1; then
    flutter pub get >/dev/null && git add pubspec.lock
  else
    echo "NOTE: flutter not on PATH; run 'flutter pub get' and commit pubspec.lock before opening the PR."
  fi
  write_upstream_file "$target"
  git commit -q --no-edit 2>/dev/null || git commit -q -m "Merge upstream edge ${target:0:7} into Monolith"
  echo "Merged upstream ${target:0:12}. Next: bash monolith/scripts/check-hooks.sh, make analyze test, then open a PR and merge it with a MERGE COMMIT."
}

# Dry run: the real sync in a detached throwaway worktree of HEAD, then the hook
# guard there, then the worktree is removed. Touches nothing here except the
# `upstream` remote and its fetched ref (a real sync sets those too).
if [ "$mode" = dry ]; then
  self=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/monolith-sync-dry.XXXXXX")
  trap 'git worktree remove --force "$tmp" >/dev/null 2>&1 || rm -rf "$tmp"; git worktree prune' EXIT
  git worktree add -q --detach "$tmp" HEAD
  rc=0
  (cd "$tmp" && bash "$self" --no-branch --url "$url" --ref "$ref") || rc=$?
  if [ $rc = 0 ] && git -C "$tmp" rev-parse -q --verify HEAD^2 >/dev/null; then
    base=$(git -C "$tmp" rev-parse HEAD^1); up=$(git -C "$tmp" rev-parse HEAD^2)
    echo "Dry run: $(git rev-list --count "$(git merge-base "$base" "$up")".."$up") upstream commits, clean merge."
    git -C "$tmp" diff --stat HEAD^1 HEAD | tail -1
    git -C "$tmp" diff HEAD^1 HEAD -- lib/compute/derivation_engine.dart | grep -E '^[-+]const int kAlgoVersion' \
      && echo "kAlgoVersion moved: expect re-derived days (PLAN Phase 6 step 4)." || echo "kAlgoVersion unchanged."
    (cd "$tmp" && bash monolith/scripts/check-hooks.sh) || rc=$?
  elif [ $rc = 2 ]; then
    echo "Dry run: conflicts a real sync would leave to resolve by hand:"
    git -C "$tmp" diff --name-only --diff-filter=U
  fi
  exit $rc
fi

if [ "$mode" = finish ]; then
  git rev-parse -q --verify MERGE_HEAD >/dev/null || { echo "No merge in progress." >&2; exit 1; }
  finish "$(git rev-parse MERGE_HEAD)"
  exit 0
fi

[ -z "$(git status --porcelain)" ] || { echo "Working tree not clean; commit or stash first." >&2; exit 1; }

if [ "$(git rev-parse --is-shallow-repository)" = true ]; then
  echo "Shallow clone: fetching full history of origin first (needed for a real merge base)."
  git fetch -q --unshallow origin
fi

if git remote get-url upstream >/dev/null 2>&1; then git remote set-url upstream "$url"; else git remote add upstream "$url"; fi
git fetch -q --no-tags upstream "+refs/heads/$ref:refs/remotes/upstream/$ref"
target=$(git rev-parse "upstream/$ref")

prev=$(sed -n 's/^sha=//p' "$UPSTREAM_FILE" | head -1)
if [ "$mode" = sync ]; then
  [ -n "$prev" ] || { echo "monolith/UPSTREAM has no sha: run with --initial first." >&2; exit 1; }
  if git merge-base --is-ancestor "$target" HEAD; then echo "Already up to date with upstream ${target:0:12}."; exit 0; fi
else
  [ -z "$prev" ] || { echo "Edge already imported at ${prev:0:12}; use a plain sync." >&2; exit 1; }
fi

if [ $new_branch = 1 ] && [ "$(git rev-parse --abbrev-ref HEAD)" = main ]; then
  git switch -q -c "upstream-sync/$(date -u +%Y%m%d)-$(git rev-parse --short "$target")"
fi

extra=(); [ "$mode" = initial ] && extra=(--allow-unrelated-histories)
echo "Merging upstream ${target:0:12} ($url $ref)..."
git merge -q --no-ff --no-commit "${extra[@]}" -m "Merge upstream edge ${target:0:7} into Monolith" "upstream/$ref" || true

# Our README always wins.
if git ls-files -u -- README.md | grep -q . || [ "$mode" = initial ]; then
  git checkout --ours -- README.md 2>/dev/null || git show HEAD:README.md > README.md
  git add README.md
fi
remove_upstream_only
reapply_no_firebase
if git ls-files -u -- pubspec.lock | grep -q .; then git checkout --theirs -- pubspec.lock; git add pubspec.lock; fi

finish "$target"
