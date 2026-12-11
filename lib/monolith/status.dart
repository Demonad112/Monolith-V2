// SPDX-License-Identifier: AGPL-3.0-only
//
// What the overlay currently has to tell the user. The banners on Today and
// the Monolith settings screen both listen to this one notifier; nothing else
// keeps warning state.

import 'package:flutter/foundation.dart';

/// A firmware build change on the strap (N9).
@immutable
class FirmwareChange {
  const FirmwareChange({required this.from, required this.to, required this.seenAt});
  final String from;
  final String to;

  /// UTC epoch ms.
  final int seenAt;
}

class MonolithStatus extends ChangeNotifier {
  MonolithStatus._();
  static final MonolithStatus instance = MonolithStatus._();

  FirmwareChange? _firmwareChange;
  bool _whoopInstalled = false;
  List<String> _exportAtRisk = const [];
  String? _exportError;

  /// An unacknowledged firmware change, or null.
  FirmwareChange? get firmwareChange => _firmwareChange;

  /// The official WHOOP app is installed on this phone (N8).
  bool get whoopInstalled => _whoopInstalled;

  /// Finished days with raw data that are not exported yet and are within one
  /// day of edge pruning them (N7). Oldest first.
  List<String> get exportAtRisk => _exportAtRisk;

  /// The last automatic export failure, or null after a success.
  String? get exportError => _exportError;

  bool get hasWarnings =>
      _firmwareChange != null ||
      _whoopInstalled ||
      _exportAtRisk.isNotEmpty ||
      _exportError != null;

  set firmwareChange(FirmwareChange? v) {
    if (identical(v, _firmwareChange)) return;
    _firmwareChange = v;
    notifyListeners();
  }

  set whoopInstalled(bool v) {
    if (v == _whoopInstalled) return;
    _whoopInstalled = v;
    notifyListeners();
  }

  set exportAtRisk(List<String> v) {
    if (listEquals(v, _exportAtRisk)) return;
    _exportAtRisk = List.unmodifiable(v);
    notifyListeners();
  }

  set exportError(String? v) {
    if (v == _exportError) return;
    _exportError = v;
    notifyListeners();
  }

  @visibleForTesting
  void debugReset() {
    _firmwareChange = null;
    _whoopInstalled = false;
    _exportAtRisk = const [];
    _exportError = null;
  }
}
