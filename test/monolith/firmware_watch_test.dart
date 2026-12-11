// SPDX-License-Identifier: AGPL-3.0-only
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/monolith/db/monolith_db.dart';
import 'package:openstrap_edge/monolith/firmware_watch.dart';
import 'package:openstrap_edge/monolith/status.dart';
import 'package:openstrap_edge/notify/notification_event.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

void main() {
  late Directory dir;
  late List<NotificationEvent> sent;
  final a = 'a' * 64, b = 'b' * 64, c = 'c' * 64;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('mono_fw_');
    useTempMonolithDb(dir);
    SharedPreferences.setMockInitialValues({});
    sent = [];
    FirmwareWatch.notify = (e) async {
      sent.add(e);
      return true;
    };
  });

  tearDown(() async {
    FirmwareWatch.debugReset();
    MonolithStatus.instance.debugReset();
    await MonolithDb.debugReset();
    dir.deleteSync(recursive: true);
  });

  Future<List<String>> logged() async => [
        for (final r in (await (await MonolithDb.instance).firmwareHistory())
            .reversed)
          r.firmware,
      ];

  test('first build is the baseline: logged, no alert', () async {
    expect(await FirmwareWatch.observe(firmware: a, serial: 'S1'), isNull);
    expect(await logged(), [a]);
    expect(sent, isEmpty);
    expect(MonolithStatus.instance.firmwareChange, isNull);
  });

  test('unchanged build adds nothing', () async {
    await FirmwareWatch.observe(firmware: a, serial: 'S1');
    expect(await FirmwareWatch.observe(firmware: a, serial: 'S1'), isNull);
    expect(await logged(), [a]);
    expect(sent, isEmpty);
  });

  test('empty build is ignored', () async {
    expect(await FirmwareWatch.observe(firmware: '  ', serial: 'S1'), isNull);
    expect(await logged(), isEmpty);
  });

  test('a change is logged, notified once and shown as a banner', () async {
    await FirmwareWatch.observe(
        firmware: a, serial: 'S1', now: DateTime(2026, 12, 10, 8));
    final change = await FirmwareWatch.observe(
        firmware: b, serial: 'S1', now: DateTime(2026, 12, 11, 8));
    expect(change?.from, a);
    expect(change?.to, b);
    expect(await logged(), [a, b]);
    expect(sent, hasLength(1));
    expect(sent.single.dedupeKey, 'monolith:firmware:$b');
    expect(sent.single.category, NotifCategory.device);
    expect(sent.single.date, '2026-12-11');
    expect(MonolithStatus.instance.firmwareChange?.to, b);
  });

  test('baseline is per strap', () async {
    await FirmwareWatch.observe(firmware: a, serial: 'S1');
    expect(await FirmwareWatch.observe(firmware: b, serial: 'S2'), isNull);
    expect(sent, isEmpty);
  });

  test('two HELLOs at once cannot both claim the baseline', () async {
    final r = await Future.wait([
      FirmwareWatch.observe(firmware: a, serial: 'S1'),
      FirmwareWatch.observe(firmware: a, serial: 'S1'),
    ]);
    expect(r, [null, null]);
    expect(await logged(), [a]);
  });

  test('restore rebuilds the banner and acknowledge clears it', () async {
    await FirmwareWatch.observe(firmware: a, serial: 'S1', now: DateTime(2026));
    await FirmwareWatch.observe(
        firmware: b, serial: 'S1', now: DateTime(2026, 2));
    MonolithStatus.instance.debugReset();

    await FirmwareWatch.restore();
    expect(MonolithStatus.instance.firmwareChange?.from, a);
    expect(MonolithStatus.instance.firmwareChange?.to, b);

    await FirmwareWatch.acknowledge();
    expect(MonolithStatus.instance.firmwareChange, isNull);
    await FirmwareWatch.restore();
    expect(MonolithStatus.instance.firmwareChange, isNull,
        reason: 'an acknowledged build stays hidden after a restart');

    await FirmwareWatch.observe(
        firmware: c, serial: 'S1', now: DateTime(2026, 3));
    MonolithStatus.instance.debugReset();
    await FirmwareWatch.restore();
    expect(MonolithStatus.instance.firmwareChange?.to, c,
        reason: 'the next change shows again');
  });

  test('restore shows nothing for a baseline alone', () async {
    await FirmwareWatch.observe(firmware: a, serial: 'S1');
    await FirmwareWatch.restore();
    expect(MonolithStatus.instance.firmwareChange, isNull);
  });

  test('short trims a build hash to 12 characters', () {
    expect(FirmwareWatch.short(a), 'a' * 12);
    expect(FirmwareWatch.short('abc'), 'abc');
  });
}
