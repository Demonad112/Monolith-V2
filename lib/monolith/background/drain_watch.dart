// SPDX-License-Identifier: AGPL-3.0-only
//
// N5: warn when the last drain is more than 6 hours old while a strap is
// paired. Edge already escalates on its record frontier (`rec_ts_hw`,
// lib/sync/sync_policy.dart StalenessTier: quiet at 12 h, notification at 48 h,
// run from background_sync.dart checkSyncStaleness). That stays as it is; this
// is the tighter overnight check the 7-night soak is judged on, keyed on
// completed offloads rather than record time, so a strap that drains but has
// nothing new (off-wrist, charging) doesn't read as a stall.
//
// A drain is edge's SYNC_COMPLETE broadcast, sent only after a complete
// offload; MonolithBackground.kt records each one natively.

import 'package:flutter/foundation.dart';

import '../../notify/notification_center.dart';
import '../../notify/notification_event.dart';
import '../../data/day_label.dart';
import '../../sync/paired_device.dart';
import '../platform/monolith_channels.dart';
import '../status.dart';
import 'models.dart';

/// No drain for longer than this while paired is a stall.
const Duration kDrainStaleAfter = Duration(hours: 6);

/// The longest stretch with no drain in the [window] before [nowMs], or null
/// with no drains at all. Time before the first drain Monolith recorded is
/// unknown and not counted. Pure, for tests.
Duration? longestGap(List<int> drainsMs, int nowMs,
    {Duration window = const Duration(hours: 24)}) {
  final sorted = drainsMs.where((t) => t <= nowMs).toList()..sort();
  if (sorted.isEmpty) return null;
  final start = nowMs - window.inMilliseconds;
  final points = <int>[
    if (sorted.first <= start) start,
    ...sorted.where((t) => t > start),
    nowMs,
  ];
  var longest = 0;
  for (var i = 1; i < points.length; i++) {
    final g = points[i] - points[i - 1];
    if (g > longest) longest = g;
  }
  return Duration(milliseconds: longest);
}

/// Pure, for tests.
bool drainStale(int? lastMs, int nowMs, {required bool paired}) =>
    paired &&
    lastMs != null &&
    nowMs - lastMs > kDrainStaleAfter.inMilliseconds;

class DrainWatch {
  DrainWatch._();

  @visibleForTesting
  static Future<List<int>> Function() history = MonolithChannels.drainHistoryMs;

  @visibleForTesting
  static Future<int?> Function() lastSyncComplete =
      MonolithChannels.lastSyncCompleteMs;

  @visibleForTesting
  static Future<bool> Function() paired =
      () async => await PairedDevice.load() != null;

  @visibleForTesting
  static Future<bool> Function(NotificationEvent e) notify =
      (e) => NotificationCenter.instance.emit(e, allowPermissionPrompt: false);

  /// Recomputes the drain picture, publishes it, and notifies once per stall.
  /// Returns the new picture, or null when the read failed (status unchanged).
  static Future<DrainInfo?> check({DateTime? now}) async {
    final at = now ?? DateTime.now();
    final nowMs = at.millisecondsSinceEpoch;
    final List<int> drains;
    final bool isPaired;
    int? last;
    try {
      drains = await history();
      last = drains.isEmpty ? null : drains.reduce((a, b) => a > b ? a : b);
      final single = await lastSyncComplete();
      if (single != null && (last == null || single > last)) last = single;
      isPaired = await paired();
    } catch (e) {
      debugPrint('[monolith] drain check failed: $e');
      return null;
    }
    final info = DrainInfo(
      lastMs: last,
      longestGap24h: longestGap([...drains, ?last], nowMs),
      stale: drainStale(last, nowMs, paired: isPaired),
    );
    MonolithStatus.instance.drain = info;
    if (info.stale) {
      final hours = (nowMs - last!) ~/ Duration.millisecondsPerHour;
      try {
        // Keyed on the drain it's about: one notification per stall. A drop
        // (quiet hours) doesn't spend the key, so the next hourly pass retries.
        await notify(NotificationEvent(
          dedupeKey: 'monolith:drain_stale:$last',
          category: NotifCategory.device,
          priority: NotifPriority.normal,
          title: 'Strap hasn\'t synced for $hours hours',
          body: 'Android may have stopped background sync. Open Monolith; '
              'Settings > Monolith shows what is blocking it.',
          date: todayLabel(at),
          route: '/today',
        ));
      } catch (e) {
        debugPrint('[monolith] drain notification failed: $e');
      }
    }
    return info;
  }

  @visibleForTesting
  static void debugReset() {
    history = MonolithChannels.drainHistoryMs;
    lastSyncComplete = MonolithChannels.lastSyncCompleteMs;
    paired = () async => await PairedDevice.load() != null;
    notify = (e) =>
        NotificationCenter.instance.emit(e, allowPermissionPrompt: false);
  }
}
