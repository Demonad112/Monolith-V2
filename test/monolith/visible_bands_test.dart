// SPDX-License-Identifier: AGPL-3.0-only
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/ble/adapters/_registry.dart';
import 'package:openstrap_edge/monolith/config.dart';
import 'package:openstrap_edge/ui2/pairing/add_device_flow.dart'
    show addDeviceScanEntries;
import 'package:openstrap_edge/ui2/pairing/pair_band_view.dart'
    show firstRunBandEntries;

void main() {
  tearDown(() => MonolithConfig.debugFlavorOverride = null);

  group('visibleBands (N2)', () {
    test('edge build: the registry passes through unchanged', () {
      expect(visibleBands(kBandRegistry), same(kBandRegistry));
      expect(addDeviceScanEntries(), hasLength(kBandRegistry.length));
    });

    test('monolith: only WHOOP 4.0 survives', () {
      MonolithConfig.debugFlavorOverride = true;
      expect(visibleBands(kBandRegistry).map((e) => e.id), ['gen4']);
      expect(visibleBands(kBandRegistry).single, same(kWhoopGen4));
    });

    test('monolith: a list without WHOOP 4.0 comes back empty', () {
      MonolithConfig.debugFlavorOverride = true;
      final notify = kBandRegistry.where((e) => !e.isFramed).toList();
      expect(notify, isNotEmpty);
      expect(visibleBands(notify), isEmpty);
    });

    test('monolith: the hooked pairing lists offer only WHOOP 4.0', () {
      MonolithConfig.debugFlavorOverride = true;
      expect(addDeviceScanEntries().map((e) => e.id), ['gen4']);
      expect(firstRunBandEntries().map((e) => e.id), ['gen4']);
    });

    test('the engine registry itself is untouched', () {
      MonolithConfig.debugFlavorOverride = true;
      expect(kBandRegistry.length, greaterThan(1));
      expect(kFramedBands.map((e) => e.id), contains('gen5'));
    });
  });

  group('hiddenFeatures (N4)', () {
    test('edge build hides nothing', () {
      expect(MonolithConfig.hiddenFeatures, isEmpty);
      for (final f in MonolithFeature.values) {
        expect(MonolithConfig.hides(f), isFalse, reason: f.name);
      }
    });

    test('monolith hides calendar, the relay, the BYOK coach and 0.14 reminders',
        () {
      MonolithConfig.debugFlavorOverride = true;
      expect(MonolithConfig.hiddenFeatures, {
        MonolithFeature.calendar,
        MonolithFeature.notificationRelay,
        MonolithFeature.byokCoach,
        MonolithFeature.reminders014,
      });
    });
  });
}
