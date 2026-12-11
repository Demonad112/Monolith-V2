#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# Phase 0, step 1: move the staged dotfiles from monolith/bootstrap/ into place.
# (They are staged under a plain folder so a GitHub web upload doesn't drop them.)
# Idempotent. Run from the repo root, then commit.
set -euo pipefail
src=monolith/bootstrap
[ -d "$src" ] || { echo "Nothing to bootstrap ($src missing)."; exit 0; }
mkdir -p .github/workflows .claude
for f in "$src"/github-workflows/*.yml; do
  [ -e "$f" ] || continue
  git mv -f "$f" ".github/workflows/$(basename "$f")" 2>/dev/null || mv -f "$f" ".github/workflows/$(basename "$f")"
done
if [ -f "$src/claude-settings.json" ]; then
  git mv -f "$src/claude-settings.json" .claude/settings.json 2>/dev/null || mv -f "$src/claude-settings.json" .claude/settings.json
fi
chmod +x monolith/scripts/*.sh
git add -A .github .claude monolith
rmdir "$src/github-workflows" "$src" 2>/dev/null || true
echo "Bootstrapped: $(ls .github/workflows | tr '\n' ' ') .claude/settings.json"
