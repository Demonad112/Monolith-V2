#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# Print an APK's identity, permissions and any Firebase/Google telemetry classes.
# If monolith/expected-permissions.txt exists (Phase 2), fail on any difference.
#   bash monolith/scripts/apk-report.sh build/app/outputs/flutter-apk/app-monolith-release.apk
set -euo pipefail
apk=${1:?usage: apk-report.sh <apk>}
sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}
aapt2=$(ls -d "$sdk"/build-tools/*/aapt2 2>/dev/null | sort -V | tail -1 || true)
[ -n "$aapt2" ] || { echo "aapt2 not found under $sdk/build-tools" >&2; exit 1; }

echo "== identity"; "$aapt2" dump badging "$apk" | grep -E "^(package|application-label|sdkVersion|targetSdkVersion):"
echo "== permissions"
perms=$("$aapt2" dump permissions "$apk" | sed -n "s/^uses-permission: name='\([^']*\)'.*/\1/p" | sort -u)
echo "$perms"
echo "== firebase / google analytics classes in dex (want 0)"
n=$(unzip -p "$apk" 'classes*.dex' | grep -a -o 'Lcom/google/firebase/[a-z]*' | sort -u | tee /dev/stderr | wc -l || true)
echo "firebase packages: $n"
fail=0
if [ -f monolith/expected-permissions.txt ]; then
  echo "== diff vs monolith/expected-permissions.txt"
  if ! diff <(grep -vE '^\s*(#|$)' monolith/expected-permissions.txt | awk '{print $1}' | sort -u) <(echo "$perms"); then
    echo "::error::Permissions differ from monolith/expected-permissions.txt"; fail=1
  fi
fi
if [ -f monolith/features/no-firebase ] && [ "$n" -gt 0 ]; then
  echo "::error::no-firebase is on but Firebase classes are in the APK"; fail=1
fi
exit $fail
