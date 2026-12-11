// SPDX-License-Identifier: AGPL-3.0-only
//
// Monolith overlay entry point. Everything Monolith adds to edge starts here.
// Edge calls into this file from one hook in lib/main.dart
// (MONOLITH-HOOK(P1)); nothing in edge depends on anything else in
// lib/monolith/.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'daily.dart';
import 'diag/crash_log.dart';
import 'firmware_watch.dart';
import 'platform/monolith_channels.dart';

/// The Gradle product flavour that builds Monolith (android/app/monolith.gradle).
const String kMonolithFlavor = 'monolith';

/// Same ceiling edge's main.dart puts on each pre-runApp init
/// (`_kStartupInitTimeout`): a hang must never hold back the first frame.
const Duration kMonolithInitTimeout = Duration(seconds: 6);

/// True only in a `--flavor monolith` build. Off under `flutter test` and in a
/// plain edge build, so edge's own suite keeps testing edge's behaviour.
bool get isMonolith => appFlavor == kMonolithFlavor;

/// Overlay startup, run once from main() just before runApp.
///
/// A no-op unless [isMonolith]. Bounded by [kMonolithInitTimeout] and never
/// throws: a failing or hanging overlay must never stop edge from starting.
class MonolithBootstrap {
  MonolithBootstrap._();

  static bool _started = false;

  /// Test seam: forces the flavour check on or off. Null uses [isMonolith].
  @visibleForTesting
  static bool? debugFlavorOverride;

  /// Test seam: replaces the init body so tests can make it throw or hang.
  @visibleForTesting
  static Future<void> Function()? debugInitBody;

  /// Whether [init] has run its body in this process.
  static bool get started => _started;

  static Future<void> init({Duration timeout = kMonolithInitTimeout}) async {
    final active = debugFlavorOverride ?? isMonolith;
    if (!active || _started) return;
    _started = true;
    try {
      await _run().timeout(timeout);
    } on TimeoutException {
      debugPrint('[monolith] bootstrap TIMED OUT after '
          '${timeout.inMilliseconds} ms — continuing without it');
    } catch (e, st) {
      debugPrint('[monolith] bootstrap failed (continuing without it): $e\n$st');
    }
  }

  static Future<void> _run() async {
    final body = debugInitBody;
    if (body != null) {
      await body();
      return;
    }
    // Kept short: this runs before the first frame. The work starts later.
    MonolithChannels.listen();
    unawaited(CrashLog.install()); // handlers wrap synchronously, folder later
    unawaited(_startServices());
  }

  static Future<void> _startServices() async {
    try {
      await FirmwareWatch.restore();
    } catch (e) {
      debugPrint('[monolith] firmware restore failed: $e');
    }
    MonolithDaily.instance.start();
  }

  @visibleForTesting
  static void debugReset() {
    _started = false;
    debugFlavorOverride = null;
    debugInitBody = null;
  }
}
