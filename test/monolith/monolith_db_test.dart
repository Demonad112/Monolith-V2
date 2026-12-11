// SPDX-License-Identifier: AGPL-3.0-only
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/monolith/db/monolith_db.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('mono_db_');
    useTempMonolithDb(dir);
  });

  tearDown(() async {
    await MonolithDb.debugReset();
    dir.deleteSync(recursive: true);
  });

  Future<List<String>> tables(Database db) async => [
        for (final r in await db.rawQuery(
            "SELECT name FROM sqlite_master WHERE type = 'table' "
            "AND name LIKE 'mono_%' ORDER BY name"))
          r['name'] as String,
      ];

  test('creates its own file at the current schema with every table', () async {
    final m = await MonolithDb.instance;
    expect(p.basename(m.db.path), MonolithDb.fileName);
    expect(await m.db.getVersion(), MonolithDb.schemaVersion);
    expect(await tables(m.db), ['mono_export_log', 'mono_firmware_log', 'mono_kv']);
  });

  test('instance is shared', () async {
    expect(identical(await MonolithDb.instance, await MonolithDb.instance),
        isTrue);
  });

  test('reopening is idempotent and keeps rows', () async {
    final path = MonolithDb.debugPath!;
    await (await MonolithDb.instance).insertFirmware(const FirmwareRow(
        seenAt: 1, deviceId: 'd', firmware: 'aa', serial: 'd'));
    await MonolithDb.debugReset();
    MonolithDb.debugFactory = databaseFactoryFfi;
    MonolithDb.debugPath = path;
    final m = await MonolithDb.instance;
    expect((await m.lastFirmware('d'))?.firmware, 'aa');
    expect(await tables(m.db), ['mono_export_log', 'mono_firmware_log', 'mono_kv']);
  });

  test('onOpen heals a file whose tables went missing', () async {
    final path = MonolithDb.debugPath!;
    final raw = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(version: 1, onCreate: (db, v) async {}));
    await raw.close();
    final m = await MonolithDb.instance;
    expect(await tables(m.db), ['mono_export_log', 'mono_firmware_log', 'mono_kv']);
  });

  test('never touches edge tables', () async {
    final m = await MonolithDb.instance;
    final names = [
      for (final r in await m.db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%'"))
        r['name'] as String,
    ];
    expect(names.every((n) => n.startsWith('mono_')), isTrue, reason: '$names');
  });

  test('lastFirmware is per device and newest first', () async {
    final m = await MonolithDb.instance;
    await m.insertFirmware(
        const FirmwareRow(seenAt: 10, deviceId: 'a', firmware: 'one'));
    await m.insertFirmware(
        const FirmwareRow(seenAt: 20, deviceId: 'b', firmware: 'bee'));
    await m.insertFirmware(
        const FirmwareRow(seenAt: 30, deviceId: 'a', firmware: 'two'));
    expect((await m.lastFirmware('a'))?.firmware, 'two');
    expect((await m.lastFirmware('b'))?.firmware, 'bee');
    expect(await m.lastFirmware('c'), isNull);
    expect([for (final r in await m.firmwareHistory()) r.firmware],
        ['two', 'bee', 'one']);
  });

  test('autoExportedDays counts only automatic exports', () async {
    final m = await MonolithDb.instance;
    ExportRow row(String kind, String day) => ExportRow(
        exportedAt: 1,
        kind: kind,
        path: '/x/$day.zip',
        fromDay: day,
        toDay: day,
        rows: 3,
        sha256: 'f' * 64);
    await m.insertExport(row('auto', '2026-12-01'));
    await m.insertExport(row('manual', '2026-12-02'));
    expect(await m.autoExportedDays(), {'2026-12-01'});
    expect((await m.exports()).length, 2);
  });

  test('mono_kv: missing is null, set replaces', () async {
    final m = await MonolithDb.instance;
    expect(await m.getValue('k'), isNull);
    await m.setValue('k', 'a');
    await m.setValue('k', 'b');
    expect(await m.getValue('k'), 'b');
  });
}
