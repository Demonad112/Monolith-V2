// SPDX-License-Identifier: AGPL-3.0-only
//
// N7: read-only queries over edge's raw tables. SELECT only; never writes,
// never touches edge's schema. sqflite runs each query on its own worker
// thread; the CSV, hash and zip work happens in an isolate (raw_export.dart).

import 'package:sqflite/sqflite.dart';

import '../../data/day_label.dart';
import 'raw_export.dart';

Future<List<String>> _columns(DatabaseExecutor db, String table) async => [
      for (final r in await db.rawQuery('PRAGMA table_info($table)'))
        r['name'] as String,
    ];

/// Column lists of the three exported tables, as the database has them.
Future<ExportColumns> readExportColumns(DatabaseExecutor db) async =>
    ExportColumns(
      onehz: await _columns(db, 'decoded_onehz'),
      rr: await _columns(db, 'decoded_rr'),
      events: await _columns(db, 'events'),
    );

/// Every row of local day [day] from the three tables, in time order.
Future<DayRows> readDay(DatabaseExecutor db, String day) async {
  final start = localDayStartSec(day);
  final end = localDayEndSec(day);
  if (start == null || end == null) {
    throw ArgumentError.value(day, 'day', 'not a YYYY-MM-DD label');
  }
  final lo = start * 1000, hi = end * 1000;
  return DayRows(
    day: day,
    startMs: lo,
    endMs: hi,
    onehz: await db.rawQuery(
        'SELECT * FROM decoded_onehz WHERE ts_ms >= ? AND ts_ms < ? '
        'ORDER BY ts_ms, device_id',
        [lo, hi]),
    rr: await db.rawQuery(
        'SELECT * FROM decoded_rr WHERE ts_ms >= ? AND ts_ms < ? '
        'ORDER BY ts_ms, device_id, beat_index',
        [lo, hi]),
    events: await db.rawQuery(
        'SELECT * FROM events WHERE ts >= ? AND ts < ? '
        'ORDER BY ts, device_id, hex',
        [start, end]),
  );
}

/// The oldest and newest 1 Hz timestamps on disk (UTC epoch ms), or null for
/// an empty table. The newest is edge's "data edge".
Future<(int, int)?> readDataSpan(DatabaseExecutor db) async {
  final r = await db.rawQuery(
      'SELECT MIN(ts_ms) AS lo, MAX(ts_ms) AS hi FROM decoded_onehz');
  final lo = r.first['lo'], hi = r.first['hi'];
  if (lo is! int || hi is! int) return null;
  return (lo, hi);
}

/// Local day labels from [fromDay] to [toDay] inclusive, ascending.
List<String> dayRange(String fromDay, String toDay) {
  final out = <String>[];
  var d = fromDay;
  while (d.compareTo(toDay) <= 0) {
    out.add(d);
    final start = localDayEndSec(d);
    if (start == null) break;
    d = dayLabelOf(DateTime.fromMillisecondsSinceEpoch(start * 1000));
  }
  return out;
}
