#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# Guard: keep our footprint on upstream (edge) files small and deliberate.
#
#  1. Every upstream file we changed or deleted since the last merged upstream
#     commit must be listed, with a reason, in monolith/hooks.allowlist.
#  2. Every file we ADDED must live in an overlay location (see OVERLAY_RE;
#     the personal keystore is listed by name, ADR 0005).
#  3. Every changed upstream .dart/.kt/.kts/.xml file must carry at least one
#     MONOLITH-HOOK marker in the lines we added, so hooks are greppable.
#
# The upstream commit comes from monolith/UPSTREAM (written by sync-upstream.sh),
# and is already in this repo's history, so no network access is needed.
# Run from the repo root. Exit 0 = clean, 1 = violation.
set -euo pipefail

ALLOW=monolith/hooks.allowlist
UPSTREAM_FILE=monolith/UPSTREAM
OVERLAY_RE='^(lib/monolith/|test/monolith/|android/app/src/monolith/|android/app/src/testMonolith/|android/app/monolith\.gradle$|android/app/monolith-personal\.jks$|monolith/|\.github/workflows/monolith-[^/]+\.ya?ml$|\.claude/|CLAUDE\.md$|Makefile$|README\.md$)'

sha=$(sed -n 's/^sha=//p' "$UPSTREAM_FILE" 2>/dev/null | head -1)
if [ -z "$sha" ]; then
  echo "::notice::monolith/UPSTREAM has no sha yet (edge not imported). Nothing to check."
  exit 0
fi
if ! git cat-file -e "$sha^{commit}" 2>/dev/null; then
  echo "::error::Upstream commit $sha is not in this clone. Use a full clone (fetch-depth: 0)."
  exit 1
fi
if ! git merge-base --is-ancestor "$sha" HEAD; then
  echo "::error::Upstream commit $sha is not an ancestor of HEAD. Was an upstream-sync PR squashed or rebased? Upstream merges must be merge commits."
  exit 1
fi

# Allowlist paths (first field), ignoring comments and blanks.
mapfile -t allowed < <(grep -vE '^\s*(#|$)' "$ALLOW" | awk '{print $1}')
# Lines without a reason.
noreason=$(grep -vE '^\s*(#|$)' "$ALLOW" | grep -v '#' || true)
fail=0
if [ -n "$noreason" ]; then
  echo "::error::hooks.allowlist entries need a '# <feature>: <why>' reason:"; echo "$noreason"; fail=1
fi

is_allowed() { local p=$1; for a in "${allowed[@]}"; do [ "$a" = "$p" ] && return 0; done; return 1; }

touched=()
while IFS=$'\t' read -r status path; do
  [ -z "${path:-}" ] && continue
  if git cat-file -e "$sha:$path" 2>/dev/null; then
    # Upstream file, modified (M) or deleted (D) or type-changed (T).
    touched+=("$path")
    if ! is_allowed "$path"; then
      echo "::error file=$path::Upstream file changed ($status) but not in $ALLOW. Move the change into the overlay, or add a hook entry with a reason."
      fail=1
      continue
    fi
    if [ "$status" = M ] && [[ "$path" =~ \.(dart|kt|kts|xml)$ ]]; then
      if ! git diff "$sha" HEAD -- "$path" | grep -E '^\+' | grep -q 'MONOLITH-HOOK'; then
        echo "::error file=$path::Hook edit has no MONOLITH-HOOK(<id>) marker comment in the added lines."
        fail=1
      fi
    fi
  else
    # A file upstream doesn't have: ours. Must be in an overlay location.
    if ! [[ "$path" =~ $OVERLAY_RE ]]; then
      echo "::error file=$path::New file outside the overlay locations. Put overlay code under lib/monolith, test/monolith, android/app/src/monolith or monolith/."
      fail=1
    fi
  fi
done < <(git diff --name-status --no-renames "$sha" HEAD)

# Stale allowlist entries (informational).
for a in "${allowed[@]}"; do
  found=0; for t in "${touched[@]:-}"; do [ "$t" = "$a" ] && found=1 && break; done
  if [ $found = 0 ] && git cat-file -e "$sha:$a" 2>/dev/null; then
    echo "::notice::Allowlist entry not currently changed: $a (remove it if the hook is gone)"
  fi
done

n=${#touched[@]}
echo "Upstream files touched: $n (allowlisted: ${#allowed[@]}). Last merged upstream: ${sha:0:12}"
exit $fail
