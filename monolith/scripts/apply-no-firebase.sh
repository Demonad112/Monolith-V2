#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# N3: build without Firebase, the same way edge's own F-Droid recipe does
# (docs/fdroid/wtf.openstrap.openstrap_edge.yml): swap in edge's maintained
# no-op bridge, drop the firebase_* packages, delete firebase_options.dart.
# Idempotent; also safe mid-merge (takes upstream's pubspec.yaml, then strips).
# Phase 2 creates monolith/features/no-firebase so sync-upstream.sh re-runs this
# after every upstream merge. Run `flutter pub get` afterwards.
set -euo pipefail
if git ls-files -u -- pubspec.yaml | grep -q .; then git checkout --theirs -- pubspec.yaml; fi
sed -i '/^  firebase_[a-z_]*:/d' pubspec.yaml
cp docs/fdroid/firebase_bridge.floss.dart lib/telemetry/firebase_bridge.dart
sed -i '1i // MONOLITH-HOOK(N3): copied from docs/fdroid/firebase_bridge.floss.dart by monolith/scripts/apply-no-firebase.sh' lib/telemetry/firebase_bridge.dart
git rm -q -f --ignore-unmatch -- lib/firebase_options.dart 2>/dev/null || true
rm -f lib/firebase_options.dart
git add pubspec.yaml lib/telemetry/firebase_bridge.dart
if grep -rln "package:firebase_" lib | grep -v '^lib/telemetry/firebase_bridge.dart$'; then
  echo "::error::Files above still import a firebase package; extend the stub or this script." >&2
  exit 1
fi
echo "no-firebase applied."
