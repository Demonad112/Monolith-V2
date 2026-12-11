#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# Linux toolchain for this repo (Claude Code cloud sessions, CI-like boxes).
#   bash monolith/scripts/setup-toolchain.sh            # Flutter 3.41.6 only: analyze + tests
#   bash monolith/scripts/setup-toolchain.sh --android  # + Android SDK: build APKs
# Needs network access to github.com, storage.googleapis.com and pub.dev (Flutter),
# plus dl.google.com (Android SDK). If the session blocks them, widen its network
# access, or let CI build the APK.
# --android needs ACCEPT_ANDROID_SDK_LICENSES=1: accepting Google's Android SDK
# licences is the repo owner's decision, so the script will not do it silently.
set -euo pipefail
FLUTTER_VERSION=3.41.6
FLUTTER_HOME=${FLUTTER_HOME:-$HOME/flutter}
want_android=0; [ "${1:-}" = --android ] && want_android=1

if ! command -v java >/dev/null || ! java -version 2>&1 | grep -qE 'version "17'; then
  echo "NOTE: JDK 17 not found (needed only for APK builds). apt: sudo apt-get install -y openjdk-17-jdk-headless"
fi

if [ ! -x "$FLUTTER_HOME/bin/flutter" ]; then
  git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$FLUTTER_HOME"
fi
export PATH="$FLUTTER_HOME/bin:$PATH"
flutter --disable-analytics >/dev/null 2>&1 || true
flutter config --no-analytics >/dev/null 2>&1 || true
got=$(flutter --version --machine 2>/dev/null | python3 -c 'import json,sys;print(json.load(sys.stdin)["frameworkVersion"])')
[ "$got" = "$FLUTTER_VERSION" ] || { echo "Flutter is $got, need $FLUTTER_VERSION" >&2; exit 1; }
flutter precache --no-ios --no-web --no-linux --no-windows --no-macos --no-fuchsia >/dev/null
echo "Flutter $got ready. Add to PATH: export PATH=\"$FLUTTER_HOME/bin:\$PATH\""

if [ $want_android = 1 ]; then
  [ "${ACCEPT_ANDROID_SDK_LICENSES:-}" = 1 ] || { echo "Set ACCEPT_ANDROID_SDK_LICENSES=1 to install the Android SDK (accepts Google's SDK licences)." >&2; exit 1; }
  export ANDROID_HOME=${ANDROID_HOME:-$HOME/Android/Sdk}
  if [ ! -x "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" ]; then
    mkdir -p "$ANDROID_HOME/cmdline-tools"
    tmp=$(mktemp -d)
    # Check https://developer.android.com/studio#command-line-tools-only for the current build number.
    clt=${ANDROID_CMDLINE_TOOLS_BUILD:-13114758}
    curl -fsSL -o "$tmp/clt.zip" "https://dl.google.com/android/repository/commandlinetools-linux-${clt}_latest.zip"
    unzip -q "$tmp/clt.zip" -d "$tmp" && mv "$tmp/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
  fi
  sm="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
  yes | "$sm" --licenses >/dev/null
  "$sm" "platform-tools" "platforms;android-36" "build-tools;36.0.0" >/dev/null
  flutter config --android-sdk "$ANDROID_HOME" >/dev/null
  echo "Android SDK ready at $ANDROID_HOME (Gradle fetches the NDK and anything else it needs on first build)."
fi
flutter doctor -v | sed -n '1,25p'
