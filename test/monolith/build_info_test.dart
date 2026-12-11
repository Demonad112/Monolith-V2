// SPDX-License-Identifier: AGPL-3.0-only
//
// pubspec.lock isn't in the APK, so build_info.dart copies the sibling pins.
// This fails when an upstream sync moves edge's pins and the copy drifts.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/monolith/build_info.dart';

String _resolvedRef(String lock, String package) {
  final m = RegExp('^  $package:\\n(?:    .*\\n)*?      resolved-ref: ([0-9a-f]{40})',
          multiLine: true)
      .firstMatch(lock);
  if (m == null) fail('$package has no resolved-ref in pubspec.lock');
  return m.group(1)!;
}

void main() {
  final lock = File('pubspec.lock').readAsStringSync();

  test('protocol SHA matches pubspec.lock', () {
    expect(kProtocolSha, _resolvedRef(lock, 'openstrap_protocol'));
  });

  test('analytics SHA matches pubspec.lock', () {
    expect(kAnalyticsSha, _resolvedRef(lock, 'openstrap_analytics'));
  });

  test('applicationId matches monolith.gradle', () {
    final gradle = File('android/app/monolith.gradle').readAsStringSync();
    expect(gradle, contains('applicationId = "$kMonolithAppId"'));
  });
}
