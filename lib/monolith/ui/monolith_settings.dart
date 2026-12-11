// SPDX-License-Identifier: AGPL-3.0-only
//
// One screen for everything the overlay adds: raw export, firmware history,
// the WHOOP app guard, and about. Reached from one row edge's Settings > Data
// group gets through a hook (monolithSettingsRows).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/day_label.dart';
import '../../ui2/activity/share.dart' show shareOrigin;
import '../../ui2/grammar.dart';
import '../../ui2/profile/profile.dart' show SetRow, goto, settingsGroup;
import '../../ui2/theme.dart';
import '../background/background_checks.dart';
import '../background/models.dart';
import '../config.dart';
import '../db/monolith_db.dart';
import '../diag/crash_log.dart';
import '../export/raw_exporter.dart';
import '../firmware_watch.dart';
import '../platform/monolith_channels.dart';
import '../status.dart';
import '../whoop_guard.dart';

/// The rows the Settings hook inserts. Empty outside the Monolith flavour.
List<Widget> monolithSettingsRows(BuildContext c) => [
      if (MonolithConfig.active)
        SetRow(LucideIcons.shieldCheck, C.teal, 'Monolith',
            sub: 'Background sync, raw export, firmware watch, WHOOP app guard, Tasker',
            onTap: () => goto(c, const MonolithSettings())),
    ];

String _gap(Duration d) =>
    d.inHours > 0 ? '${d.inHours} h ${d.inMinutes % 60} min' : '${d.inMinutes} min';

(IconData, Color) _look(CheckState s) => switch (s) {
      CheckState.ok => (LucideIcons.circleCheck, C.green),
      CheckState.warn => (LucideIcons.triangleAlert, C.orange),
      CheckState.fail => (LucideIcons.circleX, C.red),
      CheckState.unknown => (LucideIcons.circleHelp, C.n500),
      CheckState.manual => (LucideIcons.info, C.n500),
    };

String _when(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${dayLabelOf(d)} ${two(d.hour)}:${two(d.minute)}';
}

class MonolithSettings extends StatefulWidget {
  const MonolithSettings({super.key});

  @override
  State<MonolithSettings> createState() => _MonolithSettingsState();
}

class _MonolithSettingsState extends State<MonolithSettings> {
  List<ExportRow> _exports = const [];
  List<FirmwareRow> _firmware = const [];
  bool _exporting = false;

  /// N6: null until read (or when the channel fails: unknown, not off).
  bool? _tasker;

  /// Diagnostics: null until read (unknown, not off).
  bool? _diagOn;
  int? _crashes;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(BackgroundChecks.run());
    unawaited(_loadTasker());
    unawaited(_loadDiag());
  }

  Future<void> _loadTasker() async {
    try {
      final on = await MonolithChannels.taskerFeedEnabled();
      if (mounted) setState(() => _tasker = on);
    } catch (_) {/* stays unknown */}
  }

  Future<void> _flipTasker() async {
    final want = !(_tasker ?? false);
    try {
      final on = await MonolithChannels.setTaskerFeed(want);
      if (mounted) setState(() => _tasker = on);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not change the Tasker feed: $e')));
    }
  }

  Future<void> _loadDiag() async {
    try {
      final on = await CrashLog.enabled();
      final n = await CrashLog.count();
      if (mounted) {
        setState(() {
          _diagOn = on;
          _crashes = n;
        });
      }
    } catch (_) {/* stays unknown */}
  }

  Future<void> _flipDiag() async {
    try {
      await CrashLog.setEnabled(!(_diagOn ?? true));
    } catch (e) {
      _snack('Could not change diagnostics: $e');
    }
    unawaited(_loadDiag());
  }

  Future<void> _exportDiag() async {
    String msg;
    try {
      final at = await CrashLog.export();
      msg = at == null
          ? 'Nothing logged yet.'
          : 'Diagnostics exported to the backup folder.';
    } catch (e) {
      msg = 'Export failed: $e';
    }
    _snack(msg);
  }

  Future<void> _shareDiag(BuildContext c) async {
    final origin = shareOrigin(c);
    try {
      if (!await CrashLog.share(origin: origin)) _snack('Nothing logged yet.');
    } catch (e) {
      _snack('Share failed: $e');
    }
  }

  Future<void> _clearDiag() async {
    try {
      await CrashLog.clear();
    } catch (e) {
      _snack('Could not clear: $e');
    }
    unawaited(_loadDiag());
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _load() async {
    try {
      final db = await MonolithDb.instance;
      final exports = await db.exports(limit: 10);
      final firmware = await db.firmwareHistory(limit: 20);
      if (!mounted) return;
      setState(() {
        _exports = exports;
        _firmware = firmware;
      });
    } catch (_) {/* the screen still works; lists stay empty */}
  }

  Future<void> _exportRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: now.subtract(const Duration(days: 60)),
      lastDate: now,
      initialDateRange: DateTimeRange(
          start: now.subtract(const Duration(days: 4)), end: now),
    );
    if (range == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _exporting = true);
    String msg;
    try {
      final row = await RawExporter.exportRange(
          dayLabelOf(range.start), dayLabelOf(range.end));
      msg = row == null
          ? 'No raw data on the phone for those days.'
          : 'Exported ${row.rows} rows to the backup folder.';
    } catch (e) {
      msg = 'Export failed: $e';
    }
    if (!mounted) return;
    setState(() => _exporting = false);
    messenger.showSnackBar(SnackBar(content: Text(msg)));
    unawaited(_load());
  }

  Future<void> _runAuto() async {
    setState(() => _exporting = true);
    final r = await RawExporter.runAuto();
    if (!mounted) return;
    setState(() => _exporting = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(r.error ??
            (r.exported.isEmpty
                ? 'Every finished day is already exported.'
                : 'Exported ${r.exported.join(', ')}.'))));
    unawaited(_load());
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final s = MonolithStatus.instance;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Column(children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: S.x4),
            child: NavBar('Monolith'),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: s,
              builder: (c, _) => ListView(
                padding: const EdgeInsets.fromLTRB(S.x4, 0, S.x4, S.x10),
                children: [
                  settingsGroup(c, 'Background sync', [
                    SetRow(LucideIcons.refreshCw,
                        s.drain.stale ? C.red : C.teal, 'Last drain',
                        value: switch (s.drain.lastMs) {
                          final ms? => _when(ms),
                          null => '—',
                        },
                        sub: 'A completed offload from the strap',
                        chevron: false),
                    SetRow(LucideIcons.timer, C.teal, 'Longest gap, last 24 h',
                        value: switch (s.drain.longestGap24h) {
                          final g? => _gap(g),
                          null => '—',
                        },
                        sub: 'Over 6 h means background sync stalled',
                        chevron: false),
                    for (final k in s.backgroundChecks)
                      SetRow(_look(k.state).$1, _look(k.state).$2, k.title,
                          sub: k.detail,
                          chevron: k.fix != BackgroundFix.none,
                          onTap: k.fix == BackgroundFix.none
                              ? null
                              : () => unawaited(BackgroundChecks.apply(k.fix))),
                  ]),
                  settingsGroup(c, 'Raw export', [
                    SetRow(LucideIcons.archive, C.teal, 'Export finished days now',
                        sub: 'Every day not yet exported automatically. Raw rows '
                            'are pruned five days behind the newest data',
                        value: _exporting ? '…' : '',
                        chevron: false,
                        onTap: _exporting ? null : _runAuto),
                    SetRow(LucideIcons.calendarRange, C.teal, 'Export a range',
                        sub: 'One zip with 1 Hz, R-R and events per day, plus a '
                            'manifest with row counts and SHA-256',
                        chevron: false,
                        onTap: _exporting ? null : _exportRange),
                    if (s.exportAtRisk.isNotEmpty)
                      SetRow(LucideIcons.triangleAlert, C.red, 'About to be pruned',
                          value: s.exportAtRisk.join(', '), chevron: false),
                    if (s.exportError != null)
                      SetRow(LucideIcons.circleX, C.red, 'Last automatic export failed',
                          sub: s.exportError!, chevron: false),
                    for (final e in _exports.take(5))
                      SetRow(LucideIcons.fileArchive, C.n500,
                          e.fromDay == e.toDay ? e.fromDay : '${e.fromDay} to ${e.toDay}',
                          sub: '${e.kind}, ${e.rows} rows, ${_when(e.exportedAt)}',
                          chevron: false),
                  ]),
                  settingsGroup(c, 'Strap firmware', [
                    if (s.firmwareChange case final f?)
                      SetRow(LucideIcons.triangleAlert, C.red, 'Firmware changed',
                          sub: '${FirmwareWatch.short(f.from)} to '
                              '${FirmwareWatch.short(f.to)} on ${_when(f.seenAt)}. '
                              'Tap to acknowledge',
                          chevron: false,
                          onTap: () => unawaited(FirmwareWatch.acknowledge())),
                    if (_firmware.isEmpty)
                      const SetRow(LucideIcons.cpu, C.n500, 'No build recorded yet',
                          sub: 'Recorded from the strap\'s HELLO on the next connect',
                          chevron: false),
                    for (final f in _firmware.take(5))
                      SetRow(LucideIcons.cpu, C.n500, FirmwareWatch.short(f.firmware),
                          sub: 'First seen ${_when(f.seenAt)}', chevron: false),
                  ]),
                  settingsGroup(c, 'WHOOP app guard', [
                    SetRow(
                        s.whoopInstalled
                            ? LucideIcons.triangleAlert
                            : LucideIcons.shieldCheck,
                        s.whoopInstalled ? C.red : C.green,
                        s.whoopInstalled
                            ? 'Official WHOOP app installed'
                            : 'Official WHOOP app not installed',
                        sub: 'It can push strap firmware with no known downgrade',
                        chevron: false,
                        onTap: () => unawaited(WhoopGuard.check())),
                  ]),
                  settingsGroup(c, 'Tasker feed', [
                    SetRow(LucideIcons.workflow, C.teal, 'Tasker action',
                        sub: 'Lets Tasker run "Monolith: get metrics" for '
                            'today\'s scores as %mono_* variables, each with a '
                            'status. Off: Tasker can\'t see or call it',
                        toggle: _tasker,
                        value: _tasker == null ? '…' : '',
                        chevron: false,
                        onTap: _tasker == null ? null : _flipTasker),
                  ]),
                  settingsGroup(c, 'Diagnostics', [
                    SetRow(LucideIcons.bug, C.teal, 'Local crash log',
                        sub: 'Errors, crashes, why Android stopped the app, and '
                            'drain times, kept on this phone only until you '
                            'export or share them. Read by the soak script '
                            'over USB',
                        toggle: _diagOn,
                        value: _diagOn == null ? '…' : '',
                        chevron: false,
                        onTap: _diagOn == null ? null : _flipDiag),
                    SetRow(LucideIcons.fileArchive, C.teal, 'Export diagnostics',
                        sub: 'One zip in the backup folder',
                        value: switch (_crashes) {
                          final n? => '$n errors',
                          null => '—',
                        },
                        chevron: false,
                        onTap: _exportDiag),
                    Builder(
                        builder: (rc) => SetRow(
                            LucideIcons.share2, C.teal, 'Share diagnostics',
                            sub: 'The same zip, to an app you pick',
                            chevron: false,
                            onTap: () => unawaited(_shareDiag(rc)))),
                    SetRow(LucideIcons.trash2, C.n500, 'Clear diagnostics',
                        chevron: false, onTap: _clearDiag),
                  ]),
                  settingsGroup(c, 'About', [
                    const SetRow(LucideIcons.info, C.n500, 'Based on OpenStrap',
                        sub: 'Monolith is a personal build of OpenStrap edge',
                        chevron: false),
                    const SetRow(LucideIcons.scale, C.n500, 'Licence',
                        value: 'AGPL-3.0', chevron: false),
                  ]),
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
