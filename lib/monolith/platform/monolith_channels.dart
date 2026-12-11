// SPDX-License-Identifier: AGPL-3.0-only
//
// Dart side of the overlay's one platform channel. The Kotlin side is
// android/app/src/monolith/kotlin/dev/monolith_v2/strap/MonolithChannels.kt,
// registered on edge's shared engine by one hook in EdgeApplication.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class MonolithChannels {
  MonolithChannels._();

  static const MethodChannel channel = MethodChannel('monolith/native');

  /// Called (on the UI isolate) when edge's SYNC_COMPLETE broadcast arrives.
  static void Function(int atMs)? onSyncComplete;

  /// Installs the handler for calls from Kotlin. Idempotent.
  static void listen() {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'syncComplete') {
        final at = call.arguments is int
            ? call.arguments as int
            : DateTime.now().millisecondsSinceEpoch;
        try {
          onSyncComplete?.call(at);
        } catch (e) {
          debugPrint('[monolith] syncComplete handler failed: $e');
        }
        return null;
      }
      throw MissingPluginException(call.method);
    });
  }

  /// Whether [package] is installed. Needs the package in the manifest's
  /// `<queries>`. Throws on a channel failure: "unknown" is not "absent".
  static Future<bool> isPackageInstalled(String package) async =>
      await channel.invokeMethod<bool>('isPackageInstalled', {'package': package}) ??
      false;

  /// UTC epoch ms of the last SYNC_COMPLETE seen natively, or null if none.
  static Future<int?> lastSyncCompleteMs() =>
      channel.invokeMethod<int>('lastSyncCompleteMs');

  /// N6: whether the Tasker action is switched on (its components enabled).
  static Future<bool> taskerFeedEnabled() async =>
      await channel.invokeMethod<bool>('taskerFeedEnabled') ?? false;

  /// N6: switches the Tasker action on or off; returns the state now in force.
  static Future<bool> setTaskerFeed(bool enabled) async =>
      await channel.invokeMethod<bool>('setTaskerFeed', {'enabled': enabled}) ??
      false;
}
