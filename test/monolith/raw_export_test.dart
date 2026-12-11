// SPDX-License-Identifier: AGPL-3.0-only
//
// N7 against a fixture copy of edge's three raw tables (sqflite_common_ffi):
// row counts, per-file and zip SHA-256, empty-not-zero cells, events' ts_ms
// from ts seconds, the automatic pass and DST day length.

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/monolith/db/monolith_db.dart';
import 'package:openstrap_edge/monolith/export/raw_export.dart';
import 'package:openstrap_edge/monolith/export/raw_exporter.dart';
import 'package:openstrap_edge/monolith/export/raw_reader.dart';
import 'package:openstrap_edge/monolith/status.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

/// Edge's column names for the three tables (a subset of decoded_onehz's).
Future<Database> _fixture(String path) async {
  final db = await databaseFactoryFfi.openDatabase(path);
  await db.execute('''
    CREATE TABLE decoded_onehz (
      device_id TEXT NOT NULL DEFAULT '',
      ts_ms INTEGER NOT NULL DEFAULT 0,
      rec_ts INTEGER,
      counter INTEGER NOT NULL,
      hr INTEGER,
      skin_temp_c REAL,
      PRIMARY KEY (device_id, ts_ms))''');
  await db.execute('''
    CREATE TABLE decoded_rr (
      device_id TEXT NOT NULL DEFAULT '',
      ts_ms INTEGER NOT NULL DEFAULT 0,
      rec_ts INTEGER NOT NULL,
      beat_index INTEGER NOT NULL,
      rr_ts_ms INTEGER NOT NULL,
      rr_ms INTEGER NOT NULL,
      PRIMARY KEY (device_id, ts_ms, beat_index))''');
  await db.execute('''
    CREATE TABLE events (
      device_id TEXT NOT NULL DEFAULT 'primary',
      hex TEXT NOT NULL,
      event_id INTEGER,
      ts INTEGER,
      captured_at INTEGER NOT NULL,
      PRIMARY KEY (device_id, hex))''');
  return db;
}

int _ms(DateTime d) => d.millisecondsSinceEpoch;

Future<void> _onehz(Database db, DateTime at, {int? hr, double? temp}) =>
    db.insert('decoded_onehz', {
      'device_id': 'S1',
      'ts_ms': _ms(at),
      'rec_ts': _ms(at) ~/ 1000,
      'counter': _ms(at) ~/ 1000,
      'hr': hr,
      'skin_temp_c': temp,
    });

Future<void> _rr(Database db, DateTime at, int beat, int rr) =>
    db.insert('decoded_rr', {
      'device_id': 'S1',
      'ts_ms': _ms(at),
      'rec_ts': _ms(at) ~/ 1000,
      'beat_index': beat,
      'rr_ts_ms': _ms(at) + beat * rr,
      'rr_ms': rr,
    });

Future<void> _event(Database db, DateTime at, String hex) =>
    db.insert('events', {
      'device_id': 'S1',
      'hex': hex,
      'event_id': 7,
      'ts': _ms(at) ~/ 1000,
      'captured_at': _ms(at),
    });

const _meta = ExportMeta(
  appId: 'dev.monolith_v2.strap',
  appVersion: '0.13.0+83',
  protocolSha: 'p',
  analyticsSha: 'a',
  algoVersion: 1,
  timeZone: 'Test/Zone',
  kind: 'manual',
  strapSerial: 'S1',
  strapFirmware: 'f',
);

Archive _unzip(String path) =>
    ZipDecoder().decodeBytes(File(path).readAsBytesSync());

String _text(Archive z, String name) =>
    utf8.decode(z.findFile(name)!.content as List<int>);

List<List<String>> _csv(Archive z, String name) => [
      for (final l in const LineSplitter().convert(_text(z, name))) l.split(','),
    ];

void main() {
  late Directory dir;
  late Database src;
  late Directory out;
  late List<String> published;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('mono_export_');
    useTempMonolithDb(dir);
    src = await _fixture(p.join(dir.path, 'edge.db'));
    out = Directory(p.join(dir.path, 'backup'))..createSync();
    published = [];
    RawExporter.source = () async => src;
    RawExporter.meta = (kind) async => ExportMeta(
        appId: _meta.appId,
        appVersion: _meta.appVersion,
        protocolSha: _meta.protocolSha,
        analyticsSha: _meta.analyticsSha,
        algoVersion: _meta.algoVersion,
        timeZone: _meta.timeZone,
        kind: kind,
        strapSerial: _meta.strapSerial,
        strapFirmware: _meta.strapFirmware);
    RawExporter.staging = () async => Directory(p.join(dir.path, 'staging'));
    RawExporter.publish = (zip, name) async {
      final dest = p.join(out.path, name);
      await zip.copy(dest);
      published.add(name);
      return dest;
    };
  });

  tearDown(() async {
    RawExporter.debugReset();
    MonolithStatus.instance.debugReset();
    await src.close();
    await MonolithDb.debugReset();
    dir.deleteSync(recursive: true);
  });

  group('file format', () {
    test('manifest counts and hashes match the zip, cells stay empty',
        () async {
      final d = DateTime(2026, 12, 1, 10);
      final day = DayRows(
        day: '2026-12-01',
        startMs: localDayStartSec('2026-12-01')! * 1000,
        endMs: localDayEndSec('2026-12-01')! * 1000,
        onehz: [
          {'device_id': 'S1', 'ts_ms': _ms(d), 'hr': 61, 'skin_temp_c': null},
          {'device_id': 'S1', 'ts_ms': _ms(d) + 1000, 'hr': null, 'skin_temp_c': 33.5},
          {'device_id': 'S1', 'ts_ms': _ms(d) + 1500, 'hr': 0, 'skin_temp_c': null},
        ],
        rr: [
          {'device_id': 'S1', 'ts_ms': _ms(d), 'rr_ms': 980},
        ],
        events: [
          {'device_id': 'S1', 'hex': 'ab,cd', 'ts': _ms(d) ~/ 1000},
          {'device_id': 'S1', 'hex': 'ef', 'ts': null},
        ],
      );
      final cols = const ExportColumns(
        onehz: ['device_id', 'ts_ms', 'hr', 'skin_temp_c'],
        rr: ['device_id', 'ts_ms', 'rr_ms'],
        events: ['device_id', 'hex', 'ts'],
      );
      final path = p.join(dir.path, 'x.zip');
      final res = await writeRawExport(
          days: [day],
          columns: cols,
          meta: _meta,
          outPath: path,
          createdAtMs: _ms(d));

      expect(res.rows, 6);
      expect(res.sha256, sha256.convert(File(path).readAsBytesSync()).toString());

      final z = _unzip(path);
      final manifest =
          jsonDecode(_text(z, 'manifest.json')) as Map<String, dynamic>;
      expect(manifest['rows'], 6);
      expect(manifest['application_id'], 'dev.monolith_v2.strap');
      expect(manifest['from_day'], '2026-12-01');
      expect(manifest['to_day'], '2026-12-01');
      final files = {
        for (final f in manifest['files'] as List)
          (f as Map)['path'] as String: f,
      };
      expect(files.keys,
          ['2026-12-01/onehz.csv', '2026-12-01/rr.csv', '2026-12-01/events.csv']);
      for (final MapEntry(key: name, value: f) in files.entries) {
        final bytes = z.findFile(name)!.content as List<int>;
        expect(f['sha256'], sha256.convert(bytes).toString(), reason: name);
        expect(f['bytes'], bytes.length, reason: name);
        // Data lines in the CSV equal the manifest's row count.
        expect(_csv(z, name).length - 1, f['rows'], reason: name);
      }
      expect(files['2026-12-01/onehz.csv']!['rows'], 3);
      expect(files['2026-12-01/events.csv']!['rows'], 2);

      final onehz = _csv(z, '2026-12-01/onehz.csv');
      expect(onehz.first, ['device_id', 'ts_ms', 'hr', 'skin_temp_c', 'ts_local']);
      expect(onehz[1][3], '', reason: 'absent temperature stays empty');
      expect(onehz[2][2], '', reason: 'absent HR stays empty, never 0');
      expect(onehz[3][2], '0', reason: 'a real 0 stays 0');
      expect(onehz[1][4], isoLocal(_ms(d)));

      final ev = const LineSplitter()
          .convert(_text(z, '2026-12-01/events.csv'));
      expect(ev.first, 'device_id,hex,ts,ts_ms,ts_local');
      expect(ev[1], startsWith('S1,"ab,cd",${_ms(d) ~/ 1000},${_ms(d)},'),
          reason: 'events get ts_ms = ts * 1000, quoted commas survive');
      expect(ev[2], 'S1,ef,,,', reason: 'no ts: both time cells empty');

      final days = manifest['days'] as List;
      expect((days.single as Map)['covered_s'], 3 - 1,
          reason: 'distinct seconds: two rows share a second');
    });

    test('isoLocal carries the offset in force', () {
      final d = DateTime(2026, 7, 1, 12, 30, 5, 7);
      final s = isoLocal(_ms(d));
      expect(s, startsWith('2026-07-01T12:30:05.007'));
      expect(DateTime.parse(s).toUtc(), d.toUtc());
    });
  });

  group('manual range', () {
    test('reads by local-day bounds and writes empty CSVs for empty days',
        () async {
      await _onehz(src, DateTime(2026, 12, 1, 0, 0, 0), hr: 50);
      await _onehz(src, DateTime(2026, 12, 1, 23, 59, 59), hr: 51);
      await _rr(src, DateTime(2026, 12, 1, 3), 0, 1000);
      await _event(src, DateTime(2026, 12, 1, 4), '01');
      await _onehz(src, DateTime(2026, 12, 3, 12), hr: 52);
      await _onehz(src, DateTime(2026, 12, 4, 0), hr: 53); // outside

      final row = await RawExporter.exportRange('2026-12-01', '2026-12-03',
          now: DateTime(2026, 12, 10));
      expect(row, isNotNull);
      expect(row!.kind, 'manual');
      expect(row.rows, 5);
      expect(published, ['monolith-raw-2026-12-01_2026-12-03.zip']);

      final z = _unzip(row.path);
      expect(row.sha256,
          sha256.convert(File(row.path).readAsBytesSync()).toString());
      expect(_csv(z, '2026-12-01/onehz.csv').length - 1, 2);
      expect(_csv(z, '2026-12-02/onehz.csv').length - 1, 0,
          reason: 'an empty day inside the range gets header-only CSVs');
      expect(_csv(z, '2026-12-03/onehz.csv').length - 1, 1);

      final log = await (await MonolithDb.instance).exports();
      expect(log.single.sha256, row.sha256);
      expect(await (await MonolithDb.instance).autoExportedDays(), isEmpty,
          reason: 'a manual export does not stand in for the automatic one');
      expect(Directory(p.join(dir.path, 'staging')).listSync(), isEmpty,
          reason: 'the staging zip is cleaned up');
    });

    test('a range with no rows writes nothing', () async {
      expect(await RawExporter.exportRange('2026-12-01', '2026-12-02'), isNull);
      expect(published, isEmpty);
    });
  });

  group('automatic pass', () {
    test('exports each finished day once and skips empty days', () async {
      await _onehz(src, DateTime(2026, 12, 1, 8), hr: 50);
      // 2 Dec has no rows.
      await _onehz(src, DateTime(2026, 12, 3, 8), hr: 51);
      await _onehz(src, DateTime(2026, 12, 4, 8), hr: 52); // data edge
      final now = DateTime(2026, 12, 5, 9);

      final first = await RawExporter.runAuto(now: now);
      expect(first.error, isNull);
      expect(first.exported, ['2026-12-01', '2026-12-03'],
          reason: '4 Dec is not finished: the data edge is inside it');
      expect(published, [
        'monolith-raw-2026-12-01_2026-12-01.zip',
        'monolith-raw-2026-12-03_2026-12-03.zip',
      ]);
      expect(await (await MonolithDb.instance).autoExportedDays(),
          {'2026-12-01', '2026-12-03'});

      final again = await RawExporter.runAuto(now: now);
      expect(again.exported, isEmpty);
      expect(published, hasLength(2));

      await _onehz(src, DateTime(2026, 12, 5, 1), hr: 53); // edge moves on
      final third = await RawExporter.runAuto(now: DateTime(2026, 12, 6, 9));
      expect(third.exported, ['2026-12-04']);
    });

    test('never exports today, even with the edge past midnight', () async {
      await _onehz(src, DateTime(2026, 12, 4, 8));
      await _onehz(src, DateTime(2026, 12, 5, 1));
      final r = await RawExporter.runAuto(now: DateTime(2026, 12, 4, 23));
      expect(r.exported, isEmpty);
    });

    test('an empty database is not an error', () async {
      final r = await RawExporter.runAuto(now: DateTime(2026, 12, 5));
      expect(r.exported, isEmpty);
      expect(r.atRisk, isEmpty);
      expect(r.error, isNull);
    });

    test('a failing publish reports the error and the days at risk',
        () async {
      RawExporter.publish = (zip, name) async =>
          throw const FileSystemException('folder gone');
      for (var day = 1; day <= 6; day++) {
        await _onehz(src, DateTime(2026, 12, day, 8));
      }
      final r = await RawExporter.runAuto(now: DateTime(2026, 12, 7));
      expect(r.exported, isEmpty);
      expect(r.error, contains('2026-12-01'));
      // Edge is 6 Dec; retention is 5 days, so 1 and 2 Dec are within a day
      // of pruning.
      expect(r.atRisk, ['2026-12-01', '2026-12-02']);
      expect(MonolithStatus.instance.exportAtRisk, r.atRisk);
      expect(MonolithStatus.instance.exportError, r.error);
      expect(await (await MonolithDb.instance).exports(), isEmpty);
    });
  });

  group('DST', () {
    // Finds this zone's spring-forward day in 2026, if it has one. CI also runs
    // this file under TZ=America/Edmonton so the branch is exercised.
    String? springForward() {
      for (var d = DateTime(2026, 1, 1);
          d.year == 2026;
          d = DateTime(d.year, d.month, d.day + 1)) {
        final label = dayLabelOf(d);
        if (localDayLengthSec(label) == 82800) return label;
      }
      return null;
    }

    final day = springForward();

    test('a 23 h day keeps its true length and no row from the next day',
        () async {
      final p = day!.split('-').map(int.parse).toList();
      await _onehz(src, DateTime(p[0], p[1], p[2], 0, 30));
      await _onehz(src, DateTime(p[0], p[1], p[2], 23, 30));
      await _onehz(src, DateTime(p[0], p[1], p[2] + 1, 0, 30)); // next day
      final row = await RawExporter.exportRange(day, day);
      final manifest = jsonDecode(_text(_unzip(row!.path), 'manifest.json'))
          as Map<String, dynamic>;
      final d = (manifest['days'] as List).single as Map;
      expect(d['length_s'], 82800);
      expect(d['covered_s'], 2);
      expect(row.rows, 2);
    }, skip: day == null ? 'local time zone has no DST in 2026' : false);

    test('dayRange crosses the change one calendar day at a time', () {
      final p = day!.split('-').map(int.parse).toList();
      final before = dayLabelOf(DateTime(p[0], p[1], p[2] - 1));
      final after = dayLabelOf(DateTime(p[0], p[1], p[2] + 1));
      expect(dayRange(before, after), [before, day, after]);
    }, skip: day == null ? 'local time zone has no DST in 2026' : false);
  });
}
