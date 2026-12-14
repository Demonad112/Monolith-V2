// SPDX-License-Identifier: AGPL-3.0-only
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/monolith/config.dart';

void main() {
  tearDown(() => MonolithConfig.debugFlavorOverride = null);

  test('edge build: prompt unchanged', () {
    expect(monolithBrand('Unlock OpenStrap'), 'Unlock OpenStrap');
  });

  test('monolith: every locale\'s app-lock prompt names Monolith', () {
    MonolithConfig.debugFlavorOverride = true;
    final arbs = Directory('lib/l10n')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.arb'));
    final re = RegExp(r'"appLockReason":\s*"([^"]*)"');
    var n = 0;
    for (final f in arbs) {
      final m = re.firstMatch(f.readAsStringSync());
      if (m == null) continue;
      n++;
      final out = monolithBrand(m.group(1)!);
      expect(out, contains('Monolith'), reason: f.path);
      expect(out, isNot(contains('OpenStrap')), reason: f.path);
    }
    expect(n, greaterThan(0));
  });
}
