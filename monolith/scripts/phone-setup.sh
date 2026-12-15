#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# One-shot phone setup from a PC (macOS/Linux): installs the latest Monolith
# release over USB and applies the background settings adb can set. Works in
# a temp folder (adb included) and deletes it on exit. Run from a fresh clone;
# see monolith/docs/RELEASE.md.
set -euo pipefail
APP=dev.monolith_v2.strap
REPO=Demonad112/Monolith-V2
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
case "$(uname -s)" in Darwin) os=darwin ;; *) os=linux ;; esac
if command -v adb >/dev/null; then adb=adb; else
  echo "Fetching Android platform-tools (temporary)..."
  curl -fsSL "https://dl.google.com/android/repository/platform-tools-latest-$os.zip" -o "$work/pt.zip"
  unzip -q "$work/pt.zip" -d "$work"; adb="$work/platform-tools/adb"
fi
echo "Fetching the latest Monolith release..."
url=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" \
  | grep -o '"browser_download_url": *"[^"]*\.apk"' | head -1 | cut -d'"' -f4)
[ -n "$url" ] || { echo "No release APK found on $REPO"; exit 1; }
curl -fsSL "$url" -o "$work/monolith.apk"
echo "Plug in the phone (USB debugging on) and accept the prompt on screen..."
"$adb" wait-for-device
sh() { "$adb" shell "$@" 2>&1 | tr -d '\r'; }
if sh pm list packages com.whoop.android | grep -q whoop; then
  echo "STOP: the official WHOOP app is installed. Uninstall it before pairing (it can push firmware)."; exit 1
fi
"$adb" install -r "$work/monolith.apk"
for p in POST_NOTIFICATIONS BLUETOOTH_SCAN BLUETOOTH_CONNECT ACCESS_FINE_LOCATION ACTIVITY_RECOGNITION; do
  sh pm grant $APP android.permission.$p >/dev/null || true
done
sh dumpsys deviceidle whitelist +$APP
sh cmd appops set $APP RUN_ANY_IN_BACKGROUND allow
sh cmd appops set $APP RUN_IN_BACKGROUND allow
sh am set-standby-bucket $APP active || true
echo
echo "Done. Check: standby bucket $(sh am get-standby-bucket $APP | tail -1) (10 = active)."
echo "By hand on the phone: Settings > Battery > Background usage limits > Never auto sleeping apps > add Monolith;"
echo "App info > Monolith > Battery > Unrestricted. Then open Monolith and pair the WHOOP 4.0."
