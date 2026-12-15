// SPDX-License-Identifier: AGPL-3.0-only
//
// reminders014: edge 0.14's one-time alarms are held back in the flavour
// until the soak passes; edge builds keep them.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/monolith/config.dart';
import 'package:openstrap_edge/state/alarm_schedule.dart';
import 'package:openstrap_edge/ui2/profile/alarm.dart';
import 'package:openstrap_edge/ui2/theme.dart';

Future<void> _pump(WidgetTester t) async {
  t.view.physicalSize = const Size(1080, 4000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(Brightness.light),
    home: AlarmScreenView(
        connected: true, schedule: fillDefaultAlarmSchedule(const [])),
  ));
  await t.pump();
}

void main() {
  tearDown(() => MonolithConfig.debugFlavorOverride = null);

  testWidgets('edge build: one-time alarms group shows', (t) async {
    await _pump(t);
    expect(find.text('Add a one-time alarm'), findsOneWidget);
  });

  testWidgets('monolith: one-time alarms group is hidden', (t) async {
    MonolithConfig.debugFlavorOverride = true;
    await _pump(t);
    expect(find.text('Add a one-time alarm'), findsNothing);
    expect(find.text('One-time alarms'), findsNothing);
  });

  test('monolith: reminders014 is hidden, edge: shown', () {
    expect(MonolithConfig.hides(MonolithFeature.reminders014), isFalse);
    MonolithConfig.debugFlavorOverride = true;
    expect(MonolithConfig.hides(MonolithFeature.reminders014), isTrue);
  });
}
