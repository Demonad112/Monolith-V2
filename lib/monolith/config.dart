// SPDX-License-Identifier: AGPL-3.0-only
//
// What the Monolith flavour shows and hides. Edge calls in here from one-line
// hooks (MONOLITH-HOOK(N2), MONOLITH-HOOK(N4)); every answer is edge's own
// behaviour unless the build is `--flavor monolith`, so edge's test suite keeps
// testing edge.
//
// Nothing here deletes code or touches the BLE engine: hidden adapters stay in
// `kBandRegistry`, hidden features keep their code, only the doors close.

import 'package:flutter/foundation.dart';

import '../ble/adapters/_registry.dart' show BandEntry, kWhoopGen4;
import 'monolith.dart' show isMonolith;

/// Edge features the Monolith flavour hides from the UI.
enum MonolithFeature {
  /// Coach calendar context. Its READ/WRITE_CALENDAR permissions are removed
  /// in the flavour manifest (N4).
  calendar,

  /// "Buzz on app notifications". Its NotificationListenerService is removed
  /// in the flavour manifest (N4).
  notificationRelay,

  /// The bring-your-own-key AI coach: it sends data to a provider you
  /// configure (SPEC open question 5, default hidden).
  byokCoach,

  /// Held back until the 7-night soak passes (Addy, 2026-12-14): edge 0.14's
  /// one-time alarms, per-habit reminders and the per-dose "Remind me"
  /// switch (which also turns the master Medication reminders switch on).
  /// They schedule notifications and band buzzes in the background. The
  /// pre-existing Settings switches (Medication reminders, alarms) stay.
  reminders014,
}

class MonolithConfig {
  MonolithConfig._();

  /// Test seam: forces the flavour on or off. Null uses [isMonolith].
  @visibleForTesting
  static bool? debugFlavorOverride;

  /// Whether the overlay is on: the Monolith flavour, or a test override.
  static bool get active => debugFlavorOverride ?? isMonolith;

  /// What the flavour hides. Empty outside the flavour.
  static Set<MonolithFeature> get hiddenFeatures =>
      active ? MonolithFeature.values.toSet() : const <MonolithFeature>{};

  /// Whether [f] is hidden in this build. The one check every hook calls.
  static bool hides(MonolithFeature f) => hiddenFeatures.contains(f);
}

/// N2: the bands a pairing list may offer. In the Monolith flavour only the
/// WHOOP 4.0 entry of [all] survives (empty if [all] has none, e.g. the
/// notify-only sensor list); otherwise [all] unchanged. Order is preserved.
List<BandEntry> visibleBands(List<BandEntry> all) => MonolithConfig.active
    ? List<BandEntry>.unmodifiable(all.where((e) => e.id == kWhoopGen4.id))
    : all;

/// Edge's user-facing name swapped for Monolith's in strings the OS shows on
/// edge's behalf (the app-lock credential prompt). Every locale names
/// "OpenStrap" verbatim, so one replace covers them. Edge builds: unchanged.
String monolithBrand(String s) =>
    MonolithConfig.active ? s.replaceAll('OpenStrap', 'Monolith') : s;
