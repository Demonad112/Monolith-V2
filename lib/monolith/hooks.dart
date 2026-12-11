// SPDX-License-Identifier: AGPL-3.0-only
//
// Entry points edge's code calls from one-line MONOLITH-HOOKs. Every function
// here is synchronous to its caller, never throws, and does nothing outside
// the Monolith flavour, so a hook can never change edge's own behaviour or
// stall the BLE path (CLAUDE.md: hooks in ble_engine.dart are fire-and-forget).

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:openstrap_protocol/openstrap_protocol.dart' show HelloInfo;

import 'config.dart';
import 'firmware_watch.dart';

class MonolithHooks {
  MonolithHooks._();

  /// N9: a WHOOP 4.0 HELLO was parsed (lib/ble/ble_engine.dart).
  static void onGen4Hello(HelloInfo h) {
    try {
      if (!MonolithConfig.active) return;
      final fw = h.commit;
      if (fw == null || fw.trim().isEmpty) return;
      unawaited(FirmwareWatch.observe(
              firmware: fw, serial: h.serial, helloHex: h.rawHex)
          .then((_) {}, onError: (Object e) {
        debugPrint('[monolith] firmware record failed: $e');
      }));
    } catch (e) {
      debugPrint('[monolith] onGen4Hello failed: $e');
    }
  }
}
