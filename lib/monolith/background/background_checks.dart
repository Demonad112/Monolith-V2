// SPDX-License-Identifier: AGPL-3.0-only
//
// N5: is One UI letting the app run overnight? Each check reads one OS signal
// and says how to fix it. Battery optimisation and background restriction come
// from edge's own channel (lib/ble/android_background.dart); the standby
// bucket, companion association and notification state from the overlay's
// (MonolithBackground.kt). Samsung's Sleeping / Deep sleeping lists have no
// public API, so on Samsung that row only says where to look.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../ble/android_background.dart';
import '../../sync/paired_device.dart';
import '../platform/monolith_channels.dart';
import '../status.dart';
import 'models.dart';

/// Everything the checks read, gathered once.
@immutable
class BackgroundFacts {
  const BackgroundFacts({
    this.ignoringBatteryOptimizations,
    this.backgroundRestricted,
    this.standbyBucket,
    this.associations,
    this.notificationsEnabled,
    this.manufacturer,
    this.paired = false,
  });

  final bool? ignoringBatteryOptimizations;
  final bool? backgroundRestricted;
  final int? standbyBucket;
  final int? associations;
  final bool? notificationsEnabled;
  final String? manufacturer;
  final bool paired;
}

/// `UsageStatsManager.STANDBY_BUCKET_*` names. 5 is the hidden EXEMPTED.
String bucketName(int b) => switch (b) {
      5 => 'Exempted',
      10 => 'Active',
      20 => 'Working set',
      30 => 'Frequent',
      40 => 'Rare',
      45 => 'Restricted',
      50 => 'Never',
      _ => 'Bucket $b',
    };

/// The checks for [f], in display order. Pure, for tests.
List<BackgroundCheck> evaluateBackground(BackgroundFacts f) {
  final battery = switch (f.ignoringBatteryOptimizations) {
    true => const BackgroundCheck(
        id: 'battery',
        title: 'Battery: Unrestricted',
        state: CheckState.ok,
        detail: 'Exempt from battery optimisation, so Doze can\'t freeze sync'),
    false => const BackgroundCheck(
        id: 'battery',
        title: 'Battery: not Unrestricted',
        state: CheckState.fail,
        detail: 'Doze can freeze the overnight drain. Tap and allow, or set '
            'App info > Battery > Unrestricted',
        fix: BackgroundFix.batteryDialog),
    null => const BackgroundCheck(
        id: 'battery',
        title: 'Battery optimisation',
        state: CheckState.unknown,
        detail: 'Android didn\'t say. Check App info > Battery',
        fix: BackgroundFix.appSettings),
  };

  final restricted = switch (f.backgroundRestricted) {
    true => const BackgroundCheck(
        id: 'restricted',
        title: 'Background use restricted',
        state: CheckState.fail,
        detail: 'Android is blocking background work. Tap, then Battery > '
            'Unrestricted',
        fix: BackgroundFix.appSettings),
    false => const BackgroundCheck(
        id: 'restricted',
        title: 'Background use allowed',
        state: CheckState.ok,
        detail: 'Android isn\'t restricting background work'),
    null => const BackgroundCheck(
        id: 'restricted',
        title: 'Background restriction',
        state: CheckState.unknown,
        detail: 'Android didn\'t say'),
  };

  final b = f.standbyBucket;
  final bucket = b == null
      ? const BackgroundCheck(
          id: 'bucket',
          title: 'Standby bucket',
          state: CheckState.unknown,
          detail: 'Android didn\'t say')
      : BackgroundCheck(
          id: 'bucket',
          title: 'Standby bucket: ${bucketName(b)}',
          state: b <= 30
              ? CheckState.ok
              : b < 45
                  ? CheckState.warn
                  : CheckState.fail,
          detail: b <= 30
              ? 'Jobs and alarms run normally'
              : b < 45
                  ? 'Android is rationing background jobs. Unrestricted '
                      'battery usually fixes it'
                  : 'Android is barely running the app. Usually Samsung\'s '
                      'Deep sleeping list; tap, then Battery > Unrestricted',
          fix: b <= 30 ? BackgroundFix.none : BackgroundFix.appSettings);

  final a = f.associations;
  final companion = !f.paired
      ? const BackgroundCheck(
          id: 'companion',
          title: 'Companion device',
          state: CheckState.unknown,
          detail: 'No strap paired yet')
      : a == null
          ? const BackgroundCheck(
              id: 'companion',
              title: 'Companion device',
              state: CheckState.unknown,
              detail: 'This phone doesn\'t report companion associations')
          : a > 0
              ? const BackgroundCheck(
                  id: 'companion',
                  title: 'Strap associated as companion',
                  state: CheckState.ok,
                  detail: 'Android relaunches sync when the strap comes into range')
              : const BackgroundCheck(
                  id: 'companion',
                  title: 'Strap not associated as companion',
                  state: CheckState.fail,
                  detail: 'Without it Android can block restarting sync from the '
                      'background. Tap and pick the strap',
                  fix: BackgroundFix.associate);

  final notifications = switch (f.notificationsEnabled) {
    true => const BackgroundCheck(
        id: 'notifications',
        title: 'Notifications allowed',
        state: CheckState.ok,
        detail: 'Sync and warning notifications can show'),
    false => const BackgroundCheck(
        id: 'notifications',
        title: 'Notifications off',
        state: CheckState.warn,
        detail: 'Missed-drain and firmware warnings can\'t reach you. Tap to '
            'turn them on',
        fix: BackgroundFix.notificationSettings),
    null => const BackgroundCheck(
        id: 'notifications',
        title: 'Notifications',
        state: CheckState.unknown,
        detail: 'Android didn\'t say'),
  };

  return [
    battery,
    restricted,
    bucket,
    companion,
    notifications,
    if (f.manufacturer?.contains('samsung') ?? false)
      const BackgroundCheck(
          id: 'samsung_sleep',
          title: 'Samsung sleeping apps',
          state: CheckState.manual,
          detail: 'Not readable by apps. In Settings > Battery > Background '
              'usage limits, keep Monolith out of Sleeping and Deep sleeping '
              'apps, or add it to Never sleeping apps',
          fix: BackgroundFix.appSettings),
  ];
}

class BackgroundChecks {
  BackgroundChecks._();

  @visibleForTesting
  static Future<BackgroundFacts> Function() gather = _gather;

  static Future<BackgroundFacts> _gather() async {
    Map<String, Object?> s = const {};
    try {
      s = await MonolithChannels.backgroundState();
    } catch (e) {
      debugPrint('[monolith] background state failed: $e');
    }
    bool paired = false;
    try {
      paired = await PairedDevice.load() != null;
    } catch (_) {}
    return BackgroundFacts(
      ignoringBatteryOptimizations:
          await AndroidBackground.isIgnoringBatteryOptimizations(),
      backgroundRestricted: await AndroidBackground.isBackgroundRestricted(),
      standbyBucket: s['standbyBucket'] as int?,
      associations: s['associations'] as int?,
      notificationsEnabled: s['notificationsEnabled'] as bool?,
      manufacturer: s['manufacturer'] as String?,
      paired: paired,
    );
  }

  /// Reads every signal and publishes the result on [MonolithStatus]. Never throws.
  static Future<List<BackgroundCheck>> run() async {
    try {
      final checks = evaluateBackground(await gather());
      MonolithStatus.instance.backgroundChecks = checks;
      return checks;
    } catch (e) {
      debugPrint('[monolith] background checks failed: $e');
      return MonolithStatus.instance.backgroundChecks;
    }
  }

  /// Runs [fix]. The checks re-run when the app resumes from the settings page.
  static Future<void> apply(BackgroundFix fix) async {
    try {
      switch (fix) {
        case BackgroundFix.none:
          return;
        case BackgroundFix.batteryDialog:
          await AndroidBackground.requestIgnoreBatteryOptimizations();
        case BackgroundFix.appSettings:
          await MonolithChannels.openSettings('app');
        case BackgroundFix.notificationSettings:
          await MonolithChannels.openSettings('notifications');
        case BackgroundFix.associate:
          final d = await PairedDevice.load();
          if (d != null) await AndroidBackground.associateCompanion(d.remoteId);
          unawaited(run());
      }
    } catch (e) {
      debugPrint('[monolith] background fix $fix failed: $e');
    }
  }

  @visibleForTesting
  static void debugReset() => gather = _gather;
}
