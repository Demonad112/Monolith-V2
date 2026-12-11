// SPDX-License-Identifier: AGPL-3.0-only
//
// N7: when and where raw exports happen.
//
// Edge keeps decoded 1 Hz and R-R rows only `rawRetentionDays` (5) days
// behind the data edge, so a manual export alone loses raw data. The automatic
// export writes one zip per finished local day to edge's backup folder (the
// document folder picked in Data > Backup, or edge's default backup folder),
// and the log in monolith.db stops it exporting a day twice. A finished day is
// one the data edge has moved past (a drain after its local midnight landed).

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../compute/derivation_engine.dart' show kAlgoVersion, rawRetentionDays;
import '../../data/auto_backup.dart'
    show AndroidBackupStorage, backupDirectory, selectedBackupFolder;
import '../../data/day_label.dart';
import '../../data/db.dart';
import '../../state/prefs.dart';
import '../build_info.dart';
import '../db/monolith_db.dart';
import '../status.dart';
import 'raw_export.dart';
import 'raw_reader.dart';

class AutoExportOutcome {
  const AutoExportOutcome({
    required this.exported,
    required this.atRisk,
    this.error,
  });

  /// Days exported by this run, oldest first.
  final List<String> exported;

  /// Unexported days with data within one day of being pruned.
  final List<String> atRisk;
  final String? error;
}

class RawExporter {
  RawExporter._();

  /// Edge's database, read-only. Test seam.
  @visibleForTesting
  static Future<DatabaseExecutor> Function() source = LocalDb.readExecutor;

  /// Copies the finished zip to its destination and returns where it went.
  @visibleForTesting
  static Future<String> Function(File zip, String name) publish =
      publishToBackupFolder;

  /// Build and strap facts for the manifest. Test seam.
  @visibleForTesting
  static Future<ExportMeta> Function(String kind) meta = _meta;

  /// Where zips are built before publishing. Test seam.
  @visibleForTesting
  static Future<Directory> Function() staging = () async =>
      Directory(p.join((await getTemporaryDirectory()).path, 'monolith_export'));

  static bool _busy = false;

  /// Exports [fromDay]..[toDay] (inclusive) as one zip. Returns the log row,
  /// or null when the range holds no rows at all.
  static Future<ExportRow?> exportRange(String fromDay, String toDay,
      {String kind = 'manual', DateTime? now}) async {
    final db = await source();
    final days = [
      for (final d in dayRange(fromDay, toDay)) await readDay(db, d),
    ];
    if (days.every((d) => d.rowCount == 0)) return null;
    return _write(days, await readExportColumns(db), kind, now);
  }

  static Future<ExportRow> _write(List<DayRows> days, ExportColumns cols,
      String kind, DateTime? now) async {
    final at = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final name = rawExportName(days.first.day, days.last.day);
    final dir = await staging();
    final out = File(p.join(dir.path, '$at-$name'));
    try {
      final res = await writeRawExport(
          days: days,
          columns: cols,
          meta: await meta(kind),
          outPath: out.path,
          createdAtMs: at);
      final dest = await publish(out, name);
      final row = ExportRow(
          exportedAt: at,
          kind: kind,
          path: dest,
          fromDay: days.first.day,
          toDay: days.last.day,
          rows: res.rows,
          sha256: res.sha256);
      await (await MonolithDb.instance).insertExport(row);
      return row;
    } finally {
      try {
        if (await out.exists()) await out.delete();
      } catch (_) {}
    }
  }

  /// One automatic pass: export every finished day with data that has no
  /// automatic export yet, then work out which unexported days are close to
  /// being pruned. Never overlaps itself; never throws.
  static Future<AutoExportOutcome> runAuto({DateTime? now}) async {
    if (_busy) {
      return AutoExportOutcome(
          exported: const [], atRisk: MonolithStatus.instance.exportAtRisk);
    }
    _busy = true;
    final exported = <String>[];
    final pending = <String>[];
    String? error;
    try {
      final db = await source();
      final span = await readDataSpan(db);
      if (span == null) {
        MonolithStatus.instance.exportAtRisk = const [];
        return const AutoExportOutcome(exported: [], atRisk: []);
      }
      final (lo, edgeMs) = span;
      final today = todayLabel(now);
      final edgeDay = dayLabelOf(DateTime.fromMillisecondsSinceEpoch(edgeMs));
      final done = await (await MonolithDb.instance).autoExportedDays();
      ExportColumns? cols;
      for (final day in dayRange(
          dayLabelOf(DateTime.fromMillisecondsSinceEpoch(lo)), edgeDay)) {
        if (day.compareTo(today) >= 0) break;
        final end = localDayEndSec(day);
        if (end == null || end * 1000 > edgeMs) break; // not finished yet
        if (done.contains(day)) continue;
        final rows = await readDay(db, day);
        if (rows.rowCount == 0) continue;
        if (error != null) {
          pending.add(day);
          continue;
        }
        try {
          cols ??= await readExportColumns(db);
          await _write([rows], cols, 'auto', now);
          exported.add(day);
        } catch (e) {
          error = 'Raw export of $day failed: $e';
          pending.add(day);
        }
      }
      final atRisk = [
        for (final d in pending)
          if (daysBehind(d, edgeDay) >= rawRetentionDays - 1) d,
      ];
      MonolithStatus.instance
        ..exportAtRisk = atRisk
        ..exportError = error;
      return AutoExportOutcome(exported: exported, atRisk: atRisk, error: error);
    } catch (e) {
      error = 'Raw export could not run: $e';
      MonolithStatus.instance.exportError = error;
      return AutoExportOutcome(
          exported: exported,
          atRisk: MonolithStatus.instance.exportAtRisk,
          error: error);
    } finally {
      _busy = false;
    }
  }

  /// Whole calendar days from [day] to [edgeDay].
  static int daysBehind(String day, String edgeDay) =>
      calendarDaysBetween(DateTime.parse(day), DateTime.parse(edgeDay));

  static Future<ExportMeta> _meta(String kind) async {
    String? version;
    try {
      final info = await PackageInfo.fromPlatform();
      version = '${info.version}+${info.buildNumber}';
    } catch (_) {}
    String zone;
    try {
      zone = (await FlutterTimezone.getLocalTimezone()).toString();
    } catch (_) {
      zone = DateTime.now().timeZoneName;
    }
    FirmwareRow? fw;
    try {
      final h = await (await MonolithDb.instance).firmwareHistory(limit: 1);
      fw = h.isEmpty ? null : h.first;
    } catch (_) {}
    return ExportMeta(
      appId: kMonolithAppId,
      appVersion: version,
      protocolSha: kProtocolSha,
      analyticsSha: kAnalyticsSha,
      algoVersion: kAlgoVersion,
      timeZone: zone,
      kind: kind,
      strapSerial: fw?.serial,
      strapFirmware: fw?.firmware,
    );
  }

  @visibleForTesting
  static void debugReset() {
    source = LocalDb.readExecutor;
    publish = publishToBackupFolder;
    meta = _meta;
    staging = () async => Directory(
        p.join((await getTemporaryDirectory()).path, 'monolith_export'));
    _busy = false;
  }
}

/// Copies [zip] into edge's backup folder as [name] (or `name-N.zip` if taken)
/// and returns its document URI or path. A broken folder setting is an error,
/// never a silent switch to another folder (edge's rule for its backups).
Future<String> publishToBackupFolder(File zip, String name) async {
  String alt(int i) => i == 1 ? name : name.replaceFirst('.zip', '-$i.zip');
  if (Platform.isAndroid) {
    await Prefs.ensureLoaded();
    final folder = selectedBackupFolder;
    if (folder != null) {
      if (folder.uri.isEmpty) {
        throw const FileSystemException('The backup folder setting is unreadable');
      }
      for (var i = 1; i < 100; i++) {
        try {
          final r = await AndroidBackupStorage.channel
              .invokeMapMethod<String, dynamic>('write', {
            'tree': folder.uri,
            'source': zip.path,
            'name': alt(i),
          });
          if (r == null) throw const FileSystemException('Export was not written');
          return r['uri'] as String;
        } on PlatformException catch (e) {
          if ((e.message ?? '').contains('already in use')) continue;
          rethrow;
        }
      }
      throw const FileSystemException('No free file name in the backup folder');
    }
  }
  final dir = await backupDirectory();
  for (var i = 1; i < 100; i++) {
    final dest = File(p.join(dir.path, alt(i)));
    if (!await dest.exists()) return (await zip.copy(dest.path)).path;
  }
  throw const FileSystemException('No free file name in the backup folder');
}
