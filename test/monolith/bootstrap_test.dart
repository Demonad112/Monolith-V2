// SPDX-License-Identifier: AGPL-3.0-only
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/monolith/monolith.dart';

void main() {
  tearDown(MonolithBootstrap.debugReset);

  test('flavour is off under flutter test', () {
    expect(isMonolith, isFalse);
  });

  test('init is a no-op without the monolith flavour', () async {
    var ran = false;
    MonolithBootstrap.debugInitBody = () async => ran = true;
    await MonolithBootstrap.init();
    expect(ran, isFalse);
    expect(MonolithBootstrap.started, isFalse);
  });

  test('init runs its body once with the flavour on', () async {
    var runs = 0;
    MonolithBootstrap.debugFlavorOverride = true;
    MonolithBootstrap.debugInitBody = () async => runs++;
    await MonolithBootstrap.init();
    await MonolithBootstrap.init();
    expect(runs, 1);
    expect(MonolithBootstrap.started, isTrue);
  });

  test('init never throws when the body throws', () async {
    MonolithBootstrap.debugFlavorOverride = true;
    MonolithBootstrap.debugInitBody = () async => throw StateError('boom');
    await expectLater(MonolithBootstrap.init(), completes);
  });

  test('init returns when the body hangs, bounded by its timeout', () async {
    MonolithBootstrap.debugFlavorOverride = true;
    MonolithBootstrap.debugInitBody = () => Completer<void>().future;
    final sw = Stopwatch()..start();
    await MonolithBootstrap.init(timeout: const Duration(milliseconds: 100));
    expect(sw.elapsed, lessThan(const Duration(seconds: 5)));
  });
}
