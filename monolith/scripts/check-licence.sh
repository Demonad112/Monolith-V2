#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# Licence and branding guard for OUR files (the overlay). Upstream files are edge's.
#  - Overlay source files carry an SPDX header.
#  - Nothing in the overlay is noop code (PolyForm Noncommercial). Facts from
#    noop's docs are allowed only with a "facts only" citation comment.
#  - No OpenStrap image asset is copied into the overlay, and once the flavour
#    exists it has its own launcher icon (otherwise it inherits OpenStrap's).
set -euo pipefail
fail=0
overlay_dirs=(lib/monolith test/monolith android/app/src/monolith monolith/scripts)

for d in "${overlay_dirs[@]}"; do
  [ -d "$d" ] || continue
  while IFS= read -r -d '' f; do
    if ! head -5 "$f" | grep -q 'SPDX-License-Identifier: AGPL-3.0'; then
      echo "::error file=$f::Missing 'SPDX-License-Identifier: AGPL-3.0-only' header."; fail=1
    fi
    case "$f" in monolith/scripts/*) continue ;; esac   # the guards themselves name these words
    if grep -qiE 'PolyForm|Required Notice:.*noop' "$f"; then
      echo "::error file=$f::Looks like PolyForm-licensed (noop) text. noop code may not enter this repo."; fail=1
    fi
    if grep -qiE '\bnoop\b' "$f" && ! grep -qi 'facts only' "$f"; then
      echo "::error file=$f::Mentions noop without a 'facts only' citation. Re-implement from the documented facts and cite: '// Source: noop docs/<file> (facts only, re-implemented).'"; fail=1
    fi
  done < <(find "$d" -type f \( -name '*.dart' -o -name '*.kt' -o -name '*.kts' -o -name '*.sh' \) -print0)
done

# No byte-identical copies of upstream images in the overlay.
if [ -d android/app/src/monolith ]; then
  upstream_hashes=$(find android/app/src/main/res assets ios -type f \( -name '*.png' -o -name '*.webp' -o -name '*.svg' -o -name '*.jpg' \) -print0 2>/dev/null | xargs -0 -r sha256sum | awk '{print $1}' | sort -u)
  while IFS= read -r -d '' img; do
    h=$(sha256sum "$img" | awk '{print $1}')
    if grep -qx "$h" <<<"$upstream_hashes"; then
      echo "::error file=$img::Identical to an upstream (OpenStrap) image. Ship your own artwork."; fail=1
    fi
  done < <(find android/app/src/monolith -type f \( -name '*.png' -o -name '*.webp' -o -name '*.svg' -o -name '*.jpg' \) -print0)
fi
if [ -f android/app/monolith.gradle ]; then
  if ! ls android/app/src/monolith/res/mipmap-*/launcher_icon.* >/dev/null 2>&1 \
     && ! ls android/app/src/monolith/res/mipmap-anydpi-v26/launcher_icon.xml >/dev/null 2>&1; then
    echo "::error::The monolith flavour has no launcher_icon of its own, so it would ship OpenStrap's."; fail=1
  fi
fi
[ $fail = 0 ] && echo "Licence/branding guard: clean."
exit $fail
