// SPDX-License-Identifier: AGPL-3.0-only
//
// N5 checks against fake OS facts: no device needed.

import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/monolith/background/background_checks.dart';
import 'package:openstrap_edge/monolith/background/models.dart';
import 'package:openstrap_edge/monolith/status.dart';
import 'package:openstrap_edge/monolith/ui/banners.dart';

BackgroundCheck byId(List<BackgroundCheck> l, String id) =>
    l.singleWhere((c) => c.id == id);

const healthy = BackgroundFacts(
  ignoringBatteryOptimizations: true,
  backgroundRestricted: false,
  standbyBucket: 10,
  associations: 1,
  notificationsEnabled: true,
  manufacturer: 'samsung',
  paired: true,
);

void main() {
  tearDown(() {
    BackgroundChecks.debugReset();
    MonolithStatus.instance.debugReset();
  });

  test('a healthy phone is all green, plus the Samsung manual row', () {
    final l = evaluateBackground(healthy);
    expect(l.map((c) => c.id), [
      'battery',
      'restricted',
      'bucket',
      'companion',
      'notifications',
      'samsung_sleep',
    ]);
    expect(l.where((c) => c.id != 'samsung_sleep').map((c) => c.state),
        everyElement(CheckState.ok));
    expect(byId(l, 'samsung_sleep').state, CheckState.manual);
    expect(l.where((c) => c.failing), isEmpty);
  });

  test('Samsung row only on Samsung', () {
    final l = evaluateBackground(const BackgroundFacts(manufacturer: 'google'));
    expect(l.any((c) => c.id == 'samsung_sleep'), isFalse);
  });

  test('unknowns are never failures', () {
    final l = evaluateBackground(const BackgroundFacts(paired: true));
    expect(l.where((c) => c.failing), isEmpty);
    expect(byId(l, 'battery').state, CheckState.unknown);
    expect(byId(l, 'bucket').state, CheckState.unknown);
    expect(byId(l, 'companion').state, CheckState.unknown);
    expect(byId(l, 'notifications').state, CheckState.unknown);
  });

  test('each failure has a fix', () {
    final l = evaluateBackground(const BackgroundFacts(
      ignoringBatteryOptimizations: false,
      backgroundRestricted: true,
      standbyBucket: 45,
      associations: 0,
      notificationsEnabled: false,
      paired: true,
    ));
    expect(byId(l, 'battery').fix, BackgroundFix.batteryDialog);
    expect(byId(l, 'restricted').fix, BackgroundFix.appSettings);
    expect(byId(l, 'bucket').fix, BackgroundFix.appSettings);
    expect(byId(l, 'companion').fix, BackgroundFix.associate);
    expect(byId(l, 'notifications').state, CheckState.warn);
    expect(byId(l, 'notifications').fix, BackgroundFix.notificationSettings);
    expect(l.where((c) => c.failing).map((c) => c.id),
        ['battery', 'restricted', 'bucket', 'companion']);
  });

  test('standby buckets: active..frequent ok, rare warns, restricted fails', () {
    CheckState at(int b) => byId(
            evaluateBackground(BackgroundFacts(standbyBucket: b)), 'bucket')
        .state;
    expect(at(5), CheckState.ok);
    expect(at(10), CheckState.ok);
    expect(at(30), CheckState.ok);
    expect(at(40), CheckState.warn);
    expect(at(45), CheckState.fail);
    expect(at(50), CheckState.fail);
    expect(bucketName(45), 'Restricted');
  });

  test('no paired strap: companion is unknown, not failing', () {
    final l = evaluateBackground(const BackgroundFacts(associations: 0));
    expect(byId(l, 'companion').state, CheckState.unknown);
  });

  test('run publishes to status and the Today banner', () async {
    BackgroundChecks.gather = () async => const BackgroundFacts(
          ignoringBatteryOptimizations: false,
          backgroundRestricted: false,
          standbyBucket: 10,
          associations: 1,
          notificationsEnabled: true,
          paired: true,
        );
    await BackgroundChecks.run();
    final s = MonolithStatus.instance;
    expect(s.failingChecks.map((c) => c.id), ['battery']);
    expect(s.hasWarnings, isTrue);
    expect(bannerTexts(s).map((t) => t.$1), contains('Background sync at risk'));
  });

  test('a throwing gather keeps the last result', () async {
    BackgroundChecks.gather = () async => healthy;
    await BackgroundChecks.run();
    BackgroundChecks.gather = () async => throw StateError('channel');
    await BackgroundChecks.run();
    expect(MonolithStatus.instance.backgroundChecks, hasLength(6));
  });
}
