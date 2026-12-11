// SPDX-License-Identifier: AGPL-3.0-only
//
// N7: the raw export file format. Pure and isolate-safe: nothing here touches
// sqflite, platform channels or Flutter bindings, so [writeRawExport] can run
// the whole CSV, hash and zip step in an isolate (edge invariant 10).
//
// Layout of `monolith-raw-<from>_<to>.zip`:
//   manifest.json
//   <day>/onehz.csv   from decoded_onehz
//   <day>/rr.csv      from decoded_rr
//   <day>/events.csv  from events
// Every source column is kept, plus `ts_ms` (UTC epoch ms; already a column in
// the decoded tables, added for events from `ts` seconds) and `ts_local`
// (ISO 8601 with the phone's offset). Absent values are empty cells, never 0.

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';

/// The three source tables and their columns, in table order.
class ExportColumns {
  const ExportColumns({
    required this.onehz,
    required this.rr,
    required this.events,
  });
  final List<String> onehz;
  final List<String> rr;
  final List<String> events;
}

/// One local day's rows, read from edge's database.
class DayRows {
  const DayRows({
    required this.day,
    required this.startMs,
    required this.endMs,
    required this.onehz,
    required this.rr,
    required this.events,
  });

  /// Local day label, `YYYY-MM-DD` (edge's day_label.dart).
  final String day;

  /// UTC epoch ms of the local midnights that start and end the day.
  final int startMs;
  final int endMs;
  final List<Map<String, Object?>> onehz;
  final List<Map<String, Object?>> rr;
  final List<Map<String, Object?>> events;

  int get rowCount => onehz.length + rr.length + events.length;
}

/// Everything the manifest says about the build and the strap.
class ExportMeta {
  const ExportMeta({
    required this.appId,
    required this.appVersion,
    required this.protocolSha,
    required this.analyticsSha,
    required this.algoVersion,
    required this.timeZone,
    required this.kind,
    this.strapSerial,
    this.strapFirmware,
  });
  final String appId;

  /// Null when the platform couldn't say: recorded as null, not guessed.
  final String? appVersion;
  final String protocolSha;
  final String analyticsSha;
  final int algoVersion;

  /// The phone's zone name as the OS reports it (IANA where available).
  final String timeZone;

  /// `auto` or `manual`.
  final String kind;
  final String? strapSerial;
  final String? strapFirmware;
}

class RawExportResult {
  const RawExportResult({
    required this.path,
    required this.sha256,
    required this.rows,
    required this.manifest,
  });
  final String path;

  /// SHA-256 of the zip file.
  final String sha256;

  /// Total data rows across every CSV.
  final int rows;
  final Map<String, Object?> manifest;
}

/// The zip's file name for a range of days.
String rawExportName(String fromDay, String toDay) =>
    'monolith-raw-${fromDay}_$toDay.zip';

/// ISO 8601 local time with milliseconds and the UTC offset in force at
/// [ms], e.g. `2026-03-08T03:00:00.000-06:00`.
String isoLocal(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final off = d.timeZoneOffset;
  final sign = off.isNegative ? '-' : '+';
  final abs = off.abs();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}'
      'T${two(d.hour)}:${two(d.minute)}:${two(d.second)}'
      '.${d.millisecond.toString().padLeft(3, '0')}'
      '$sign${two(abs.inHours)}:${two(abs.inMinutes % 60)}';
}

String _cell(Object? v) {
  if (v == null) return '';
  if (v is Uint8List) {
    final b = StringBuffer();
    for (final x in v) {
      b.write(x.toRadixString(16).padLeft(2, '0'));
    }
    return b.toString();
  }
  final s = v.toString();
  if (s.contains(',') || s.contains('"') || s.contains('\n') || s.contains('\r')) {
    return '"${s.replaceAll('"', '""')}"';
  }
  return s;
}

/// One CSV: header of [columns] plus `ts_ms` (if the table lacks it) and
/// `ts_local`, then one line per row. [tsMs] gives a row's UTC epoch ms, or
/// null when the row has no time (then both time cells are empty).
String buildCsv(
  List<String> columns,
  List<Map<String, Object?>> rows,
  int? Function(Map<String, Object?> row) tsMs,
) {
  final addTsMs = !columns.contains('ts_ms');
  final header = [...columns, if (addTsMs) 'ts_ms', 'ts_local'];
  final b = StringBuffer()..writeln(header.join(','));
  for (final r in rows) {
    final ms = tsMs(r);
    final cells = [
      for (final c in columns) _cell(r[c]),
      if (addTsMs) ms == null ? '' : '$ms',
      ms == null ? '' : isoLocal(ms),
    ];
    b.writeln(cells.join(','));
  }
  return b.toString();
}

int? _int(Object? v) => v is int ? v : (v is num ? v.toInt() : null);

/// Seconds of the day with at least one 1 Hz row (any device). Distinct
/// seconds, so a day's coverage never exceeds its true length (82 800 s on a
/// spring-forward day, 90 000 s on fall-back).
int coveredSeconds(DayRows d) => {
      for (final r in d.onehz)
        if (_int(r['ts_ms']) case final ms?) ms ~/ 1000,
    }.length;

String _sha(List<int> bytes) => sha256.convert(bytes).toString();

/// Builds the zip at [outPath] in a separate isolate. Returns its hash, row
/// count and manifest. [days] must be in ascending order and non-empty.
Future<RawExportResult> writeRawExport({
  required List<DayRows> days,
  required ExportColumns columns,
  required ExportMeta meta,
  required String outPath,
  required int createdAtMs,
}) =>
    Isolate.run(() => writeRawExportSync(
        days: days,
        columns: columns,
        meta: meta,
        outPath: outPath,
        createdAtMs: createdAtMs));

/// The body of [writeRawExport], callable directly in tests.
Future<RawExportResult> writeRawExportSync({
  required List<DayRows> days,
  required ExportColumns columns,
  required ExportMeta meta,
  required String outPath,
  required int createdAtMs,
}) async {
  if (days.isEmpty) throw ArgumentError('no days to export');
  final files = <String, List<int>>{};
  final fileMeta = <Map<String, Object?>>[];
  final dayMeta = <Map<String, Object?>>[];
  var total = 0;
  for (final d in days) {
    final tables = <String, (List<String>, List<Map<String, Object?>>, int? Function(Map<String, Object?>))>{
      'onehz.csv': (columns.onehz, d.onehz, (r) => _int(r['ts_ms'])),
      'rr.csv': (columns.rr, d.rr, (r) => _int(r['ts_ms'])),
      'events.csv': (
        columns.events,
        d.events,
        (r) => switch (_int(r['ts'])) { final s? => s * 1000, null => null }
      ),
    };
    for (final MapEntry(key: name, value: (cols, rows, ts)) in tables.entries) {
      final bytes = utf8.encode(buildCsv(cols, rows, ts));
      final path = '${d.day}/$name';
      files[path] = bytes;
      fileMeta.add({
        'path': path,
        'rows': rows.length,
        'bytes': bytes.length,
        'sha256': _sha(bytes),
      });
      total += rows.length;
    }
    dayMeta.add({
      'day': d.day,
      'start_ms': d.startMs,
      'end_ms': d.endMs,
      'length_s': (d.endMs - d.startMs) ~/ 1000,
      'covered_s': coveredSeconds(d),
    });
  }
  final manifest = <String, Object?>{
    'format': 'monolith-raw/1',
    'created_at_ms': createdAtMs,
    'created_at_local': isoLocal(createdAtMs),
    'kind': meta.kind,
    'application_id': meta.appId,
    'app_version': meta.appVersion,
    'strap': {'serial': meta.strapSerial, 'firmware': meta.strapFirmware},
    'protocol_sha': meta.protocolSha,
    'analytics_sha': meta.analyticsSha,
    'algo_version': meta.algoVersion,
    'time_zone': meta.timeZone,
    'from_day': days.first.day,
    'to_day': days.last.day,
    'rows': total,
    'files': fileMeta,
    'days': dayMeta,
  };
  final manifestBytes =
      utf8.encode(const JsonEncoder.withIndent('  ').convert(manifest));

  final out = File(outPath);
  await out.parent.create(recursive: true);
  final zip = ZipFileEncoder()..create(outPath);
  try {
    zip.addArchiveFile(ArchiveFile.bytes('manifest.json', manifestBytes));
    for (final MapEntry(key: path, value: bytes) in files.entries) {
      zip.addArchiveFile(ArchiveFile.bytes(path, bytes));
    }
  } finally {
    await zip.close();
  }
  final digest = await sha256.bind(out.openRead()).first;
  return RawExportResult(
      path: outPath, sha256: digest.toString(), rows: total, manifest: manifest);
}
