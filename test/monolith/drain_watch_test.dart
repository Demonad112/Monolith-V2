// SPDX-License-Identifier: AGPL-3.0-only
//
// N5 last-drain warning and longest gap, against fake drain history.

import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/monolith/background/drain_watch.dart';
import 'package:openstrap_edge/monolith/status.dart';
import 'package:openstrap_edge/monolith/ui/banners.dart';
import 'package:openstrap_edge/notify/notification_event.dart';

const h = Duration.millisecondsPerHour;

void main() {
  final now = DateTime.utc(2026, 12, 11, 15);
  final nowMs = now.millisecondsSinceEpoch;

  group('longestGap', () {
    test('no drains is unknown, not zero', () {
      expect(longestGap(const [], nowMs), isNull);
    });

    test('counts the gap up to now', () {
      expect(longestGap([nowMs - 2 * h, nowMs - 9 * h], nowMs),
          const Duration(hours: 7));
      expect(longestGap([nowMs - 8 * h], nowMs), const Duration(hours: 8));
    });

    test('clamps to the 24 h window when an older drain anchors it', () {
      expect(longestGap([nowMs - 30 * h], nowMs), const Duration(hours: 24));
      expect(longestGap([nowMs - 30 * h, nowMs - 4 * h], nowMs),
          const Duration(hours: 20));
    });

    test('time before the first recorded drain is not counted', () {
      expect(longestGap([nowMs - 5 * h, nowMs - 1 * h], nowMs),
          const Duration(hours: 4));
    });

    test('ignores future timestamps', () {
      expect(longestGap([nowMs + h], nowMs), isNull);
    });
  });

  test('drainStale needs a pairing and a known drain over 6 h old', () {
    expect(drainStale(nowMs - 7 * h, nowMs, paired: true), isTrue);
    expect(drainStale(nowMs - 6 * h, nowMs, paired: true), isFalse);
    expect(drainStale(nowMs - 7 * h, nowMs, paired: false), isFalse);
    expect(drainStale(null, nowMs, paired: true), isFalse);
  });

  group('check', () {
    late List<NotificationEvent> sent;
    late List<int> drains;
    late int? single;
    late bool paired;

    setUp(() {
      MonolithStatus.instance.debugReset();
      sent = [];
      drains = [];
      single = null;
      paired = true;
      DrainWatch.history = () async => drains;
      DrainWatch.lastSyncComplete = () async => single;
      DrainWatch.paired = () async => paired;
      DrainWatch.notify = (e) async {
        sent.add(e);
        return true;
      };
    });

    tearDown(() {
      DrainWatch.debugReset();
      MonolithStatus.instance.debugReset();
    });

    test('fresh: no warning', () async {
      drains = [nowMs - 2 * h];
      final i = await DrainWatch.check(now: now);
      expect(i!.stale, isFalse);
      expect(i.lastMs, nowMs - 2 * h);
      expect(sent, isEmpty);
      expect(MonolithStatus.instance.hasWarnings, isFalse);
    });

    test('stale: banner and a notification keyed on the drain', () async {
      final last = nowMs - 7 * h;
      drains = [nowMs - 20 * h, last];
      final i = await DrainWatch.check(now: now);
      expect(i!.stale, isTrue);
      expect(i.longestGap24h, const Duration(hours: 13));
      expect(sent.single.dedupeKey, 'monolith:drain_stale:$last');
      expect(sent.single.title, contains('7 hours'));
      expect(bannerTexts(MonolithStatus.instance).first.$1,
          contains('hasn\'t synced'));
      // Same stall an hour later: same key, so NotificationCenter fires it once.
      await DrainWatch.check(now: now.add(const Duration(hours: 1)));
      expect(sent.map((e) => e.dedupeKey).toSet(), hasLength(1));
    });

    test('not paired: no warning however old', () async {
      paired = false;
      drains = [nowMs - 30 * h];
      expect((await DrainWatch.check(now: now))!.stale, isFalse);
      expect(sent, isEmpty);
    });

    test('never drained: everything unknown', () async {
      final i = await DrainWatch.check(now: now);
      expect(i!.lastMs, isNull);
      expect(i.longestGap24h, isNull);
      expect(i.stale, isFalse);
    });

    test('falls back to last_sync_complete_ms without history', () async {
      single = nowMs - 3 * h;
      final i = await DrainWatch.check(now: now);
      expect(i!.lastMs, nowMs - 3 * h);
      expect(i.longestGap24h, const Duration(hours: 3));
    });

    test('a failed read leaves status alone', () async {
      DrainWatch.history = () async => throw StateError('channel');
      expect(await DrainWatch.check(now: now), isNull);
    });
  });
}
