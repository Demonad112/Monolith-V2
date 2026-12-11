// SPDX-License-Identifier: AGPL-3.0-only
//
// N10: replays captured WHOOP 4.0 BLE notifications through protocol's framing
// and edge's single decode point (`decodeSubstrate`), and reduces the result
// to a small summary that a corpus case pins in `expected.json`.
// Layout and capture steps: monolith/docs/CORPUS.md.

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:openstrap_edge/compute/substrate.dart';
import 'package:openstrap_protocol/openstrap_protocol.dart' as proto;

/// Where the private corpus is checked out: `$MONOLITH_CORPUS`, else a sibling
/// `../Monolith-corpus`. Null when neither exists (tests then skip).
Directory? findCorpus() {
  final env = Platform.environment['MONOLITH_CORPUS'];
  for (final path in [
    if (env != null && env.isNotEmpty) env,
    '../Monolith-corpus',
  ]) {
    final d = Directory(path);
    if (Directory('${d.path}/cases').existsSync()) return d;
  }
  return null;
}

/// One notification payload per line, hex. Blank lines and `#` comments are
/// skipped; when a line has several fields (e.g. `<ts_ms> <hex>`), the last
/// one is the payload.
List<List<int>> readNotifications(String text) {
  final out = <List<int>>[];
  for (final raw in const LineSplitter().convert(text)) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final hex = line.split(RegExp(r'[\s,]+')).last;
    out.add(proto.hexToBytes(hex));
  }
  return out;
}

/// Frames the notifications as one BLE session would, decodes every valid
/// frame's inner bytes through edge's `decodeSubstrate`, and summarises.
/// Every number here is a count or a sum of decoded values; nothing is
/// biometric beyond what the private corpus already holds.
Map<String, Object?> replay(List<List<int>> notifications) {
  final reasm = proto.FrameReassembler();
  final frames = <proto.Frame>[];
  for (final n in notifications) {
    frames.addAll(reasm.feed(n));
  }
  final inners = [
    for (final f in frames)
      if (f.valid) _hex(f.inner),
  ];
  final s = decodeSubstrate(inners);
  final hrs = s.hr.where((h) => h > 0).toList();
  return {
    'notifications': notifications.length,
    'frames': frames.length,
    'valid_frames': inners.length,
    'lost_frames': reasm.lostFrames,
    'resyncs': reasm.resyncs,
    'records': s.tsSec.length,
    'ts_first': s.tsSec.isEmpty ? null : s.tsSec.first,
    'ts_last': s.tsSec.isEmpty ? null : s.tsSec.last,
    'hr_seconds': hrs.length,
    'hr_sum': hrs.fold<int>(0, (a, b) => a + b),
    'rr_beats': s.rrMs.length,
    'rr_sum_ms': s.rrMs.fold<double>(0, (a, b) => a + b).round(),
    'substrate_sha256':
        sha256.convert(utf8.encode(jsonEncode(s.toJson()))).toString(),
  };
}

String _hex(List<int> b) =>
    b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
