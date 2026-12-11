// SPDX-License-Identifier: AGPL-3.0-only
//
// N9: record the WHOOP 4.0 firmware build and say so when it changes.
//
// Edge parses the gen4 firmware build (`HelloInfo.commit`, the hex token after
// the serial in the GET_HELLO_HARVARD reply) but only stores firmware for gen5.
// The first value seen for a strap is its baseline; any later different value
// is logged, notified once and shown as a banner until acknowledged. A change
// the user didn't cause is the warning sign that the official app (or anything
// else) pushed firmware, which has no known downgrade.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/day_label.dart';
import '../notify/notification_center.dart';
import '../notify/notification_event.dart';
import 'db/monolith_db.dart';
import 'status.dart';

class FirmwareWatch {
  FirmwareWatch._();

  /// SharedPreferences key holding the firmware build the user acknowledged.
  static const String ackKey = 'monolith.firmware_ack';

  static Future<void> _tail = Future<void>.value();

  /// Test seam for the notification. Defaults to edge's single emitter.
  @visibleForTesting
  static Future<bool> Function(NotificationEvent e) notify =
      (e) => NotificationCenter.instance.emit(e, allowPermissionPrompt: false);

  /// Records one HELLO observation. Returns the change it found, or null for
  /// a baseline or an unchanged build. Calls are serialised so two HELLOs in
  /// quick succession can't both claim the baseline.
  static Future<FirmwareChange?> observe({
    required String firmware,
    String? serial,
    String? helloHex,
    DateTime? now,
  }) {
    final done = Completer<FirmwareChange?>();
    final prev = _tail;
    _tail = done.future.then((_) {}, onError: (_) {});
    prev.whenComplete(() async {
      try {
        done.complete(await _observe(firmware, serial, helloHex, now));
      } catch (e, st) {
        done.completeError(e, st);
      }
    });
    return done.future;
  }

  static Future<FirmwareChange?> _observe(
      String firmware, String? serial, String? helloHex, DateTime? now) async {
    final fw = firmware.trim();
    if (fw.isEmpty) return null;
    final at = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final device = (serial ?? '').trim();
    final db = await MonolithDb.instance;
    final last = await db.lastFirmware(device);
    if (last != null && last.firmware == fw) return null;
    await db.insertFirmware(FirmwareRow(
        seenAt: at,
        deviceId: device,
        firmware: fw,
        serial: serial,
        helloHex: helloHex));
    if (last == null) return null; // baseline
    final change = FirmwareChange(from: last.firmware, to: fw, seenAt: at);
    MonolithStatus.instance.firmwareChange = change;
    final day = dayLabelOf(DateTime.fromMillisecondsSinceEpoch(at));
    await notify(NotificationEvent(
      // Fired once per new build, ever.
      dedupeKey: 'monolith:firmware:$fw',
      category: NotifCategory.device,
      priority: NotifPriority.normal,
      title: 'Strap firmware changed',
      body: 'The WHOOP 4.0 reports a new firmware build '
          '(${short(last.firmware)} to ${short(fw)}). Monolith did not do this. '
          'Check that the official WHOOP app is not installed.',
      date: day,
    ));
    return change;
  }

  /// Rebuilds the banner from the log at startup: the newest build for the
  /// newest strap, if it is not that strap's baseline and not acknowledged.
  static Future<void> restore() async {
    final db = await MonolithDb.instance;
    final history = await db.firmwareHistory(limit: 200);
    if (history.isEmpty) return;
    final newest = history.first;
    final sameDevice =
        history.where((r) => r.deviceId == newest.deviceId).toList();
    if (sameDevice.length < 2) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(ackKey) == newest.firmware) return;
    MonolithStatus.instance.firmwareChange = FirmwareChange(
        from: sameDevice[1].firmware, to: newest.firmware, seenAt: newest.seenAt);
  }

  /// The user has seen the change: hide the banner until the next one.
  static Future<void> acknowledge() async {
    final change = MonolithStatus.instance.firmwareChange;
    if (change == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(ackKey, change.to);
    MonolithStatus.instance.firmwareChange = null;
  }

  /// First 12 characters of a build hash, for display.
  static String short(String fw) => fw.length <= 12 ? fw : fw.substring(0, 12);

  @visibleForTesting
  static void debugReset() {
    _tail = Future<void>.value();
    notify = (e) =>
        NotificationCenter.instance.emit(e, allowPermissionPrompt: false);
  }
}
