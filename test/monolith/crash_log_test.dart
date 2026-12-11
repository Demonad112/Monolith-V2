// SPDX-License-Identifier: AGPL-3.0-only

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/monolith/diag/crash_log.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late Directory diag;
  var clock = DateTime(2026, 12, 11, 3);

  File log() => File(p.join(diag.path, CrashLog.fileName));
  List<Map<String, dynamic>> lines() => log().existsSync()
      ? [
          for (final l in log().readAsLinesSync())
            if (l.trim().isNotEmpty) jsonDecode(l) as Map<String, dynamic>
        ]
      : [];

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('crash_log_test');
    diag = Directory(p.join(tmp.path, 'monolith', 'diag'));
    CrashLog.debugReset();
    CrashLog.dirSource = () async => diag;
    clock = DateTime(2026, 12, 11, 3);
    CrashLog.now = () => clock;
  });

  tearDown(() async {
    CrashLog.debugReset();
    await tmp.delete(recursive: true);
  });

  test('errors caught before the folder is known are written once it is', () async {
    CrashLog.record('platform', 'early boom', StackTrace.current);
    expect(log().existsSync(), isFalse);
    expect(await CrashLog.enabled(), isTrue); // resolves the folder
    final l = lines();
    expect(l, hasLength(1));
    expect(l.single['source'], 'platform');
    expect(l.single['error'], 'early boom');
    expect(l.single['t'], clock.millisecondsSinceEpoch);
    expect(l.single['stack'], isA<String>());
  });

  test('the same error inside a minute is written once', () async {
    await CrashLog.enabled();
    CrashLog.record('flutter', 'same', null);
    clock = clock.add(const Duration(seconds: 30));
    CrashLog.record('flutter', 'same', null);
    CrashLog.record('flutter', 'other', null);
    clock = clock.add(const Duration(seconds: 61));
    CrashLog.record('flutter', 'same', null);
    expect(lines().map((e) => e['error']), ['same', 'other', 'same']);
  });

  test('at most maxPerRun records per run', () async {
    await CrashLog.enabled();
    for (var i = 0; i < CrashLog.maxPerRun + 5; i++) {
      CrashLog.record('platform', 'e$i', null);
    }
    expect(lines(), hasLength(CrashLog.maxPerRun));
  });

  test('switching off stops writing and keeps what is logged', () async {
    await CrashLog.enabled();
    CrashLog.record('platform', 'before', null);
    await CrashLog.setEnabled(false);
    expect(await CrashLog.enabled(), isFalse);
    expect(File(p.join(diag.path, CrashLog.offMarker)).existsSync(), isTrue);
    CrashLog.record('platform', 'while off', null);
    expect(lines().map((e) => e['error']), ['before']);
    await CrashLog.setEnabled(true);
    CrashLog.record('platform', 'after', null);
    expect(lines().map((e) => e['error']), ['before', 'after']);
  });

  test('a file past maxBytes keeps its newer half', () async {
    await CrashLog.enabled();
    final big = List.generate(2000, (i) => '{"n":$i,"pad":"${'x' * 600}"}');
    log().writeAsStringSync('${big.join('\n')}\n');
    expect(log().lengthSync(), greaterThan(CrashLog.maxBytes));
    CrashLog.record('platform', 'newest', null);
    final raw = log().readAsLinesSync();
    expect(raw.first, startsWith('{"n":1000,'));
    expect(jsonDecode(raw.last)['error'], 'newest');
    expect(log().lengthSync(), lessThan(CrashLog.maxBytes));
  });

  test('count and clear', () async {
    await CrashLog.enabled();
    CrashLog.record('platform', 'a', null);
    CrashLog.record('platform', 'b', null);
    File(p.join(diag.path, 'drains.log')).writeAsStringSync('1\tx\n');
    expect(await CrashLog.count(), 2);
    await CrashLog.setEnabled(false);
    await CrashLog.clear();
    expect(await CrashLog.count(), 0);
    expect(File(p.join(diag.path, 'drains.log')).existsSync(), isFalse);
    expect(await CrashLog.enabled(), isFalse, reason: 'clear keeps the setting');
  });

  test('export zips the logs and meta.json, or returns null when empty', () async {
    Archive? got;
    String? gotName;
    CrashLog.publish = (zip, name) async {
      got = ZipDecoder().decodeBytes(zip.readAsBytesSync());
      gotName = name;
      return '/backup/$name';
    };
    expect(await CrashLog.export(), isNull);
    expect(got, isNull);

    CrashLog.record('platform', 'boom', null);
    File(p.join(diag.path, 'exits.jsonl')).writeAsStringSync('{"reason":"anr"}\n');
    final at = await CrashLog.export();
    expect(at, '/backup/monolith-diag-2026-12-11T0300.zip');
    expect(gotName, 'monolith-diag-2026-12-11T0300.zip');
    final names = got!.files.map((f) => f.name).toSet();
    expect(names, {'meta.json', 'crash.jsonl', 'exits.jsonl'});
    final meta = jsonDecode(utf8.decode(got!.findFile('meta.json')!.content))
        as Map<String, dynamic>;
    expect(meta['app_id'], 'dev.monolith_v2.strap');
  });

  test('install wraps both handlers and still calls the earlier ones', () async {
    final savedFlutter = FlutterError.onError;
    final dispatcher = PlatformDispatcher.instance;
    final savedPlatform = dispatcher.onError;
    var priorFlutter = 0;
    var priorPlatform = 0;
    FlutterError.onError = (_) => priorFlutter++;
    dispatcher.onError = (_, _) {
      priorPlatform++;
      return true;
    };
    try {
      await CrashLog.install();
      FlutterError.onError!(FlutterErrorDetails(
          exception: StateError('framework'), library: 'widgets'));
      FlutterError.onError!(FlutterErrorDetails(
          exception: StateError('quiet'), silent: true));
      final handled = dispatcher.onError!(StateError('async'), StackTrace.empty);
      expect(handled, isTrue);
      expect(priorFlutter, 2);
      expect(priorPlatform, 1);
      final l = lines();
      expect(l.map((e) => e['source']), ['flutter', 'platform']);
      expect(l.first['library'], 'widgets');
      expect(l.first['error'], contains('framework'));
    } finally {
      FlutterError.onError = savedFlutter;
      dispatcher.onError = savedPlatform;
    }
  });

  test('share hands the same zip to the share sheet, false when empty', () async {
    String? gotName;
    Set<String>? names;
    CrashLog.shareFile = (zip, name, origin) async {
      gotName = name;
      names = ZipDecoder()
          .decodeBytes(zip.readAsBytesSync())
          .files
          .map((f) => f.name)
          .toSet();
    };
    expect(await CrashLog.share(), isFalse);
    expect(gotName, isNull);
    CrashLog.record('platform', 'boom', null);
    expect(await CrashLog.share(), isTrue);
    expect(gotName, 'monolith-diag-2026-12-11T0300.zip');
    expect(names, {'meta.json', 'crash.jsonl'});
  });
}
