// SPDX-License-Identifier: AGPL-3.0-only
//
// N5 value types shared by the checks, the drain watch, MonolithStatus and the
// UI. No logic and no imports beyond Flutter's foundation.

import 'package:flutter/foundation.dart';

enum CheckState {
  ok,

  /// Works, but worth fixing.
  warn,

  /// Will cost overnight data.
  fail,

  /// The OS couldn't say. Never shown as a failure.
  unknown,

  /// No API can read it (Samsung's sleeping lists): a place to look, not a result.
  manual,
}

/// What tapping a check does.
enum BackgroundFix {
  none,

  /// The system "ignore battery optimisations?" dialog (edge's channel).
  batteryDialog,

  /// App info, where One UI keeps Battery > Unrestricted.
  appSettings,

  /// This app's notification settings.
  notificationSettings,

  /// Edge's companion association dialog for the paired strap.
  associate,
}

@immutable
class BackgroundCheck {
  const BackgroundCheck({
    required this.id,
    required this.title,
    required this.state,
    required this.detail,
    this.fix = BackgroundFix.none,
  });

  final String id;
  final String title;
  final CheckState state;
  final String detail;
  final BackgroundFix fix;

  bool get failing => state == CheckState.fail;

  @override
  bool operator ==(Object other) =>
      other is BackgroundCheck &&
      other.id == id &&
      other.title == title &&
      other.state == state &&
      other.detail == detail &&
      other.fix == fix;

  @override
  int get hashCode => Object.hash(id, title, state, detail, fix);

  @override
  String toString() => 'BackgroundCheck($id, $state)';
}

/// The last-drain picture. Every field is null when unknown, never 0.
@immutable
class DrainInfo {
  const DrainInfo({this.lastMs, this.longestGap24h, this.stale = false});

  /// UTC epoch ms of the last completed offload (edge's SYNC_COMPLETE).
  final int? lastMs;

  /// Longest stretch without a drain in the last 24 h, counting only time
  /// Monolith was recording drains.
  final Duration? longestGap24h;

  /// A strap is paired and the last drain is older than the threshold.
  final bool stale;

  @override
  bool operator ==(Object other) =>
      other is DrainInfo &&
      other.lastMs == lastMs &&
      other.longestGap24h == longestGap24h &&
      other.stale == stale;

  @override
  int get hashCode => Object.hash(lastMs, longestGap24h, stale);
}
