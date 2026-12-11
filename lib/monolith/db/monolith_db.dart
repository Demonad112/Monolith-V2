// SPDX-License-Identifier: AGPL-3.0-only
//
// monolith.db: the overlay's own SQLite file (ADR 0004). Edge's schema is never
// touched; everything Monolith needs to remember lives here.
//
// Version ladder rules are edge's (AGENTS.md invariant 11): additive,
// idempotent, `if (oldV < N)` steps, and `onOpen` re-runs the creators so a
// half-migrated file heals itself.

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// One firmware observation from a WHOOP 4.0 HELLO (N9).
class FirmwareRow {
  const FirmwareRow({
    required this.seenAt,
    required this.deviceId,
    required this.firmware,
    this.serial,
    this.helloHex,
  });

  /// UTC epoch ms.
  final int seenAt;
  final String deviceId;
  final String firmware;
  final String? serial;
  final String? helloHex;

  Map<String, Object?> toMap() => {
        'seen_at': seenAt,
        'device_id': deviceId,
        'firmware': firmware,
        'serial': serial,
        'hello_hex': helloHex,
      };

  static FirmwareRow fromMap(Map<String, Object?> m) => FirmwareRow(
        seenAt: m['seen_at'] as int,
        deviceId: m['device_id'] as String,
        firmware: m['firmware'] as String,
        serial: m['serial'] as String?,
        helloHex: m['hello_hex'] as String?,
      );
}

/// One finished raw export (N7).
class ExportRow {
  const ExportRow({
    required this.exportedAt,
    required this.kind,
    required this.path,
    required this.fromDay,
    required this.toDay,
    required this.rows,
    required this.sha256,
  });

  /// UTC epoch ms.
  final int exportedAt;

  /// `auto` or `manual`.
  final String kind;

  /// Where the zip went: a document URI or a file path.
  final String path;
  final String fromDay;
  final String toDay;
  final int rows;

  /// SHA-256 of the zip.
  final String sha256;

  Map<String, Object?> toMap() => {
        'exported_at': exportedAt,
        'kind': kind,
        'path': path,
        'from_day': fromDay,
        'to_day': toDay,
        'rows': rows,
        'sha256': sha256,
      };

  static ExportRow fromMap(Map<String, Object?> m) => ExportRow(
        exportedAt: m['exported_at'] as int,
        kind: m['kind'] as String,
        path: m['path'] as String,
        fromDay: m['from_day'] as String,
        toDay: m['to_day'] as String,
        rows: m['rows'] as int,
        sha256: m['sha256'] as String,
      );
}

class MonolithDb {
  MonolithDb._(this.db);

  static const String fileName = 'monolith.db';
  static const int schemaVersion = 2;

  final Database db;

  static Future<MonolithDb>? _opening;

  /// Test seam: the factory and path to open. Null uses sqflite and the app's
  /// databases directory.
  @visibleForTesting
  static DatabaseFactory? debugFactory;
  @visibleForTesting
  static String? debugPath;

  /// The shared handle, opened once per isolate.
  static Future<MonolithDb> get instance => _opening ??= _open().catchError(
        (Object e) {
          _opening = null; // let the next caller retry
          throw e;
        },
      );

  static Future<MonolithDb> _open() async {
    final factory = debugFactory ?? databaseFactory;
    final path =
        debugPath ?? p.join(await factory.getDatabasesPath(), fileName);
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onCreate: (db, v) => _upgrade(db, 0, v),
        onUpgrade: _upgrade,
        onOpen: _createAll,
      ),
    );
    return MonolithDb._(db);
  }

  static Future<void> _upgrade(Database db, int oldV, int newV) async {
    // v2 adds mono_kv. Every table is CREATE IF NOT EXISTS, so one pass
    // covers any step.
    if (oldV < 2) await _createAll(db);
  }

  static Future<void> _createAll(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS mono_firmware_log (
        seen_at INTEGER NOT NULL,
        device_id TEXT NOT NULL,
        firmware TEXT NOT NULL,
        serial TEXT,
        hello_hex TEXT
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_mono_fw_device '
        'ON mono_firmware_log(device_id, seen_at)');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS mono_export_log (
        exported_at INTEGER NOT NULL,
        kind TEXT NOT NULL,
        path TEXT NOT NULL,
        from_day TEXT NOT NULL,
        to_day TEXT NOT NULL,
        rows INTEGER NOT NULL,
        sha256 TEXT NOT NULL
      )
    ''');
    // Small overlay state (acks, once-a-day markers). Kept here, not in
    // SharedPreferences: edge's backup guards require every prefs key to have
    // a backup policy in edge's own tables, which the overlay must not edit.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS mono_kv (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
  }

  @visibleForTesting
  static Future<void> debugReset() async {
    final opening = _opening;
    _opening = null;
    if (opening != null) {
      try {
        await (await opening).db.close();
      } catch (_) {}
    }
    debugFactory = null;
    debugPath = null;
  }

  // ── key/value ──

  Future<String?> getValue(String key) async {
    final rows = await db.query('mono_kv',
        columns: ['value'], where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> setValue(String key, String value) => db.insert(
      'mono_kv', {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace);

  // ── firmware (N9) ──

  Future<FirmwareRow?> lastFirmware(String deviceId) async {
    final rows = await db.query('mono_firmware_log',
        where: 'device_id = ?',
        whereArgs: [deviceId],
        orderBy: 'seen_at DESC, rowid DESC',
        limit: 1);
    return rows.isEmpty ? null : FirmwareRow.fromMap(rows.first);
  }

  Future<void> insertFirmware(FirmwareRow r) =>
      db.insert('mono_firmware_log', r.toMap());

  Future<List<FirmwareRow>> firmwareHistory({int limit = 50}) async => [
        for (final m in await db.query('mono_firmware_log',
            orderBy: 'seen_at DESC, rowid DESC', limit: limit))
          FirmwareRow.fromMap(m),
      ];

  // ── exports (N7) ──

  Future<void> insertExport(ExportRow r) =>
      db.insert('mono_export_log', r.toMap());

  Future<List<ExportRow>> exports({int limit = 50}) async => [
        for (final m in await db.query('mono_export_log',
            orderBy: 'exported_at DESC, rowid DESC', limit: limit))
          ExportRow.fromMap(m),
      ];

  /// Day labels covered by an automatic export. Manual exports don't count:
  /// they can land anywhere, and the automatic one is what the backup folder
  /// relies on.
  Future<Set<String>> autoExportedDays() async => {
        for (final m in await db.query('mono_export_log',
            columns: ['from_day'], where: "kind = 'auto'"))
          m['from_day'] as String,
      };
}
