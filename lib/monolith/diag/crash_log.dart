// SPDX-License-Identifier: AGPL-3.0-only
//
// Local crash log for the soak and for bug reports. Dart errors that reach
// FlutterError.onError or PlatformDispatcher.onError are appended, one JSON
// object per line, to <external files>/monolith/diag/crash.jsonl, next to the
// JVM crashes, process exit reasons and drain diary MonolithDiag.kt writes.
// Nothing leaves the phone: `adb pull` (monolith/scripts/soak-pull.sh) or the
// export in Settings > Monolith > Diagnostics, which zips the folder into
// edge's backup folder or hands it to the share sheet (the person's choice).
//
// On by default so the soak captures from the first night with no setup. It is
// local only (no network, no SDK, no biometrics: error text, stack traces, exit
// reasons and drain times), and nothing leaves the phone unless the person
// exports or shares it. A file named "off" in the folder stops all writing;
// the settings switch makes and removes it, so Kotlin and Dart read one
// setting.
//
// Edge's TelemetryService installs its handlers earlier in main(); these wrap
// them and always call through, so edge's capture is unchanged.

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show PlatformDispatcher, Rect;

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../build_info.dart';
import '../export/raw_exporter.dart' show publishToBackupFolder;

class CrashLog {
  CrashLog._();

  static const String fileName = 'crash.jsonl';
  static const String offMarker = 'off';

  /// Files in the folder that the export takes (MonolithDiag.kt writes the
  /// last three).
  static const List<String> files = [fileName, 'exits.jsonl', 'drains.log'];

  /// Past this a file keeps only its newer half.
  static const int maxBytes = 1 << 20;

  /// Records kept per process run; a render loop can throw every frame.
  static const int maxPerRun = 100;

  /// The same error again inside this window is not written again.
  static const Duration repeatWindow = Duration(minutes: 1);

  static const int _maxStack = 8 * 1024;

  /// The diag folder. Test seam.
  @visibleForTesting
  static Future<Directory?> Function() dirSource = _defaultDir;

  /// Where an export zip goes. Test seam (defaults to edge's backup folder).
  @visibleForTesting
  static Future<String> Function(File zip, String name) publish =
      publishToBackupFolder;

  /// Opens the share sheet for a zip. Test seam.
  @visibleForTesting
  static Future<void> Function(File zip, String name, Rect? origin) shareFile =
      _shareFile;

  /// Clock. Test seam.
  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  static Directory? _dir;
  static bool _installed = false;
  static int _written = 0;
  static final List<Map<String, Object?>> _early = [];
  static final Map<String, DateTime> _lastSeen = {};

  static Future<Directory?> _defaultDir() async {
    final base = Platform.isAndroid
        ? await getExternalStorageDirectory()
        : await getApplicationSupportDirectory();
    return base == null ? null : Directory(p.join(base.path, 'monolith', 'diag'));
  }

  /// Wraps the global error handlers (sync, before the first frame), then
  /// finds the folder and writes anything caught meanwhile. Never throws.
  static Future<void> install() async {
    if (_installed) return;
    _installed = true;
    final priorFlutter = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails d) {
      if (!d.silent) {
        record('flutter', d.exceptionAsString(), d.stack,
            library: d.library);
      }
      priorFlutter?.call(d);
    };
    final dispatcher = PlatformDispatcher.instance;
    final priorPlatform = dispatcher.onError;
    dispatcher.onError = (Object error, StackTrace stack) {
      record('platform', '$error', stack);
      return priorPlatform?.call(error, stack) ?? false;
    };
    await _resolve();
  }

  static Future<Directory?> _resolve() async {
    if (_dir != null) return _dir;
    try {
      final d = await dirSource();
      if (d == null) return null;
      await d.create(recursive: true);
      _dir = d;
      final pending = List.of(_early);
      _early.clear();
      for (final r in pending) {
        _write(r);
      }
    } catch (e) {
      debugPrint('[monolith] crash log folder unavailable: $e');
    }
    return _dir;
  }

  /// Appends one error. Sync and never throws: it runs inside error handlers.
  static void record(String source, String error, StackTrace? stack,
      {String? library}) {
    try {
      final t = now();
      final key = '$source|${error.length > 200 ? error.substring(0, 200) : error}';
      final last = _lastSeen[key];
      if (last != null && t.difference(last) < repeatWindow) return;
      _lastSeen[key] = t;
      if (_written >= maxPerRun) return;
      _written++;
      var s = stack?.toString();
      if (s != null && s.length > _maxStack) s = s.substring(0, _maxStack);
      final r = <String, Object?>{
        't': t.millisecondsSinceEpoch,
        'local': t.toIso8601String(),
        'source': source,
        'error': error,
        'library': ?library,
        'stack': ?s,
      };
      if (_dir == null) {
        if (_early.length < 20) _early.add(r);
        return;
      }
      _write(r);
    } catch (_) {}
  }

  static void _write(Map<String, Object?> r) {
    final d = _dir;
    if (d == null || File(p.join(d.path, offMarker)).existsSync()) return;
    final f = File(p.join(d.path, fileName));
    if (f.existsSync() && f.lengthSync() > maxBytes) {
      final lines = f.readAsLinesSync();
      f.writeAsStringSync('${lines.skip(lines.length ~/ 2).join('\n')}\n');
    }
    f.writeAsStringSync('${jsonEncode(r)}\n', mode: FileMode.append, flush: true);
  }

  /// Whether the diag files are being written.
  static Future<bool> enabled() async {
    final d = await _resolve();
    return d != null && !File(p.join(d.path, offMarker)).existsSync();
  }

  /// Switches writing on or off for Dart and Kotlin both. Keeps what's logged.
  static Future<void> setEnabled(bool on) async {
    final d = await _resolve();
    if (d == null) throw const FileSystemException('No diagnostics folder');
    final f = File(p.join(d.path, offMarker));
    if (on) {
      if (await f.exists()) await f.delete();
    } else {
      await f.writeAsString('Diagnostics switched off in Settings > Monolith.\n');
    }
  }

  /// Records in crash.jsonl (Dart and JVM).
  static Future<int> count() async {
    final d = await _resolve();
    if (d == null) return 0;
    final f = File(p.join(d.path, fileName));
    if (!await f.exists()) return 0;
    return (await f.readAsLines()).where((l) => l.trim().isNotEmpty).length;
  }

  /// Deletes the logged files (not the on/off setting).
  static Future<void> clear() async {
    final d = await _resolve();
    if (d == null) return;
    for (final n in files) {
      final f = File(p.join(d.path, n));
      if (await f.exists()) await f.delete();
    }
  }

  /// Zips the folder plus a meta.json (app version, OS) into the backup folder.
  /// Returns where it went, or null when there is nothing to export.
  static Future<String?> export() =>
      _withZip((zip, name) => publish(zip, name));

  /// Zips the folder plus a meta.json and hands it to the system share sheet,
  /// so the person picks where it goes. Returns false when nothing is logged.
  static Future<bool> share({Rect? origin}) async =>
      await _withZip((zip, name) async {
        await shareFile(zip, name, origin);
        return name;
      }) !=
      null;

  static Future<String?> _withZip(
      Future<String> Function(File zip, String name) use) async {
    final d = await _resolve();
    if (d == null) throw const FileSystemException('No diagnostics folder');
    String? version;
    try {
      final info = await PackageInfo.fromPlatform();
      version = '${info.version}+${info.buildNumber}';
    } catch (_) {}
    final t = now();
    final meta = <String, Object?>{
      'app_id': kMonolithAppId,
      'app_version': version,
      'os': Platform.operatingSystemVersion,
      'exported_at': t.toIso8601String(),
    };
    final stamp = t.toIso8601String().substring(0, 16).replaceAll(':', '');
    final name = 'monolith-diag-$stamp.zip';
    final tmp = await Directory.systemTemp.createTemp('monolith_diag');
    try {
      final out = p.join(tmp.path, name);
      final dirPath = d.path;
      final n = await Isolate.run(() => writeDiagZipSync(dirPath, out, meta));
      if (n == 0) return null;
      return await use(File(out), name);
    } finally {
      try {
        await tmp.delete(recursive: true);
      } catch (_) {}
    }
  }

  static Future<void> _shareFile(File zip, String name, Rect? origin) async {
    await Share.shareXFiles(
        [XFile(zip.path, mimeType: 'application/zip', name: name)],
        sharePositionOrigin: origin);
  }

  @visibleForTesting
  static void debugReset() {
    _dir = null;
    _installed = false;
    _written = 0;
    _early.clear();
    _lastSeen.clear();
    dirSource = _defaultDir;
    publish = publishToBackupFolder;
    shareFile = _shareFile;
    now = DateTime.now;
  }
}

/// Writes [CrashLog.files] found in [dir] plus meta.json to [out]. Returns how
/// many log files went in. Runs in an isolate.
int writeDiagZipSync(String dir, String out, Map<String, Object?> meta) {
  final present = [
    for (final n in CrashLog.files)
      if (File(p.join(dir, n)).existsSync()) n,
  ];
  if (present.isEmpty) return 0;
  final zip = ZipFileEncoder()..create(out);
  zip.addArchiveFile(ArchiveFile.bytes('meta.json',
      utf8.encode(const JsonEncoder.withIndent('  ').convert(meta))));
  for (final n in present) {
    zip.addArchiveFile(
        ArchiveFile.bytes(n, File(p.join(dir, n)).readAsBytesSync()));
  }
  zip.closeSync();
  return present.length;
}
