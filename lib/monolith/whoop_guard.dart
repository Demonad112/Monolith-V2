// SPDX-License-Identifier: AGPL-3.0-only
//
// N8: warn while the official WHOOP app is installed. It can push strap
// firmware, and no downgrade is known. Checked at app open and once a day;
// banner while installed, one notification per local day at most.

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/day_label.dart';
import '../notify/notification_center.dart';
import '../notify/notification_event.dart';
import 'platform/monolith_channels.dart';
import 'status.dart';

class WhoopGuard {
  WhoopGuard._();

  /// Play listing id of the official app (verified 2026-12-11). Also in the
  /// flavour manifest's `<queries>`.
  static const String whoopPackage = 'com.whoop.android';

  /// The local day the notification last reached the OS.
  static const String notifiedDayKey = 'monolith.whoop_notified_day';

  @visibleForTesting
  static Future<bool> Function() isInstalled =
      () => MonolithChannels.isPackageInstalled(whoopPackage);

  @visibleForTesting
  static Future<bool> Function(NotificationEvent e) notify =
      (e) => NotificationCenter.instance.emit(e, allowPermissionPrompt: false);

  /// Checks once. Returns whether the app is installed, or null when the check
  /// itself failed (the banner keeps its last state then).
  static Future<bool?> check({DateTime? now}) async {
    final bool installed;
    try {
      installed = await isInstalled();
    } catch (e) {
      debugPrint('[monolith] WHOOP app check failed: $e');
      return null;
    }
    MonolithStatus.instance.whoopInstalled = installed;
    if (!installed) return false;
    final day = todayLabel(now);
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(notifiedDayKey) == day) return true;
    final shown = await notify(NotificationEvent(
      dedupeKey: 'monolith:whoop_app:$day',
      category: NotifCategory.device,
      priority: NotifPriority.normal,
      title: 'The official WHOOP app is installed',
      body: 'It can update the strap\'s firmware, and no downgrade is known. '
          'Uninstall it, and never let the strap connect to it.',
      date: day,
    ));
    // Spend the day only on a real present, so quiet hours don't eat it.
    if (shown) await prefs.setString(notifiedDayKey, day);
    return true;
  }

  @visibleForTesting
  static void debugReset() {
    isInstalled = () => MonolithChannels.isPackageInstalled(whoopPackage);
    notify = (e) =>
        NotificationCenter.instance.emit(e, allowPermissionPrompt: false);
  }
}
