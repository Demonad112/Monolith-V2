// SPDX-License-Identifier: AGPL-3.0-only
//
// The installed case runs against a fake package check, so the official WHOOP
// app never needs to go on the phone (CLAUDE.md "Device testing").

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/monolith/db/monolith_db.dart';
import 'package:openstrap_edge/monolith/status.dart';
import 'package:openstrap_edge/monolith/whoop_guard.dart';
import 'package:openstrap_edge/notify/notification_event.dart';

import 'support.dart';

void main() {
  late List<NotificationEvent> sent;
  late bool installed;
  late bool shown;

  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('mono_guard_');
    useTempMonolithDb(tmp);
    sent = [];
    installed = true;
    shown = true;
    WhoopGuard.isInstalled = () async => installed;
    WhoopGuard.notify = (e) async {
      sent.add(e);
      return shown;
    };
  });

  tearDown(() async {
    await MonolithDb.debugReset();
    tmp.deleteSync(recursive: true);
    WhoopGuard.debugReset();
    MonolithStatus.instance.debugReset();
  });

  final day1 = DateTime(2026, 12, 11, 9);
  final day1Later = DateTime(2026, 12, 11, 21);
  final day2 = DateTime(2026, 12, 12, 9);

  test('absent: no banner, no notification', () async {
    installed = false;
    expect(await WhoopGuard.check(now: day1), isFalse);
    expect(MonolithStatus.instance.whoopInstalled, isFalse);
    expect(sent, isEmpty);
  });

  test('installed: banner and one notification per local day', () async {
    expect(await WhoopGuard.check(now: day1), isTrue);
    expect(await WhoopGuard.check(now: day1Later), isTrue);
    expect(MonolithStatus.instance.whoopInstalled, isTrue);
    expect(sent, hasLength(1));
    expect(sent.single.dedupeKey, 'monolith:whoop_app:2026-12-11');
    expect(sent.single.date, '2026-12-11');

    expect(await WhoopGuard.check(now: day2), isTrue);
    expect(sent, hasLength(2));
    expect(sent.last.dedupeKey, 'monolith:whoop_app:2026-12-12');
  });

  test('a notification that did not show does not spend the day', () async {
    shown = false; // quiet hours, permission off, …
    await WhoopGuard.check(now: day1);
    shown = true;
    await WhoopGuard.check(now: day1Later);
    await WhoopGuard.check(now: day1Later);
    expect(sent, hasLength(2));
  });

  test('uninstalling clears the banner', () async {
    await WhoopGuard.check(now: day1);
    installed = false;
    expect(await WhoopGuard.check(now: day1Later), isFalse);
    expect(MonolithStatus.instance.whoopInstalled, isFalse);
  });

  test('a failed check keeps the last banner state', () async {
    await WhoopGuard.check(now: day1);
    WhoopGuard.isInstalled = () async => throw StateError('channel down');
    expect(await WhoopGuard.check(now: day1Later), isNull);
    expect(MonolithStatus.instance.whoopInstalled, isTrue);
  });

  test('package id is declared in the flavour manifest <queries>', () {
    final manifest =
        File('android/app/src/monolith/AndroidManifest.xml').readAsStringSync();
    expect(WhoopGuard.whoopPackage, 'com.whoop.android');
    expect(
        RegExp(r'<queries>[\s\S]*android:name="com\.whoop\.android"'
                r'[\s\S]*</queries>')
            .hasMatch(manifest),
        isTrue);
  });
}
