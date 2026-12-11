// SPDX-License-Identifier: AGPL-3.0-only
//
// The overlay's clock. Edge keeps one long-lived engine alive behind its
// foreground service, so a Dart timer runs whether or not the app is open.
// Each pass is cheap when there is nothing to do.
//
//  - WHOOP app guard (N8): at app open and once a local day.
//  - Background checks and last-drain warning (N5): at app open and resume,
//    hourly, and after each SYNC_COMPLETE.
//  - Raw export (N7): after each SYNC_COMPLETE (edge's own broadcast after an
//    offload) and hourly, so a finished day is exported soon after the drain
//    that finished it.

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/day_label.dart';
import 'background/background_checks.dart';
import 'background/drain_watch.dart';
import 'export/raw_exporter.dart';
import 'platform/monolith_channels.dart';
import 'whoop_guard.dart';

class MonolithDaily with WidgetsBindingObserver {
  MonolithDaily._();
  static final MonolithDaily instance = MonolithDaily._();

  /// Let startup finish (edge opens and migrates its database) before the
  /// first pass.
  static const Duration firstPassDelay = Duration(seconds: 90);
  static const Duration period = Duration(hours: 1);

  /// After a SYNC_COMPLETE, wait for edge's post-drain derive to settle.
  static const Duration afterSyncDelay = Duration(minutes: 2);

  Timer? _timer;
  Timer? _syncTimer;
  String? _guardDay;
  bool _started = false;

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    MonolithChannels.onSyncComplete = (_) {
      unawaited(DrainWatch.check());
      _syncTimer?.cancel();
      _syncTimer = Timer(afterSyncDelay, () => unawaited(_export()));
    };
    Timer(firstPassDelay, () {
      unawaited(tick());
      _timer = Timer.periodic(period, (_) => unawaited(tick()));
    });
    unawaited(_guard(force: true)); // app open
    unawaited(_background());
  }

  /// Stops the timers and the lifecycle observer.
  void stop() {
    _timer?.cancel();
    _syncTimer?.cancel();
    _timer = _syncTimer = null;
    if (_started) WidgetsBinding.instance.removeObserver(this);
    _started = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_guard(force: true));
      unawaited(_background()); // back from a settings page the checks opened
    }
  }

  Future<void> tick() async {
    await _guard();
    await _background();
    await _export();
  }

  Future<void> _background() async {
    await BackgroundChecks.run();
    await DrainWatch.check();
  }

  Future<void> _guard({bool force = false}) async {
    final today = todayLabel();
    if (!force && _guardDay == today) return;
    if (await WhoopGuard.check() != null) _guardDay = today;
  }

  Future<void> _export() async {
    final r = await RawExporter.runAuto();
    if (r.exported.isNotEmpty || r.error != null) {
      debugPrint('[monolith] auto export: ${r.exported.length} day(s)'
          '${r.error == null ? '' : ', ${r.error}'}');
    }
  }
}
