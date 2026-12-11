// SPDX-License-Identifier: AGPL-3.0-only
//
// N10: real-strap captures replayed through protocol and edge's decode point,
// compared to the expected summaries checked into the PRIVATE corpus repo
// (captures are Addy's biometric data and never enter this public repo).
// Skips when the corpus isn't checked out. See monolith/docs/CORPUS.md.
//
//   MONOLITH_CORPUS=../Monolith-corpus flutter test test/monolith/corpus_replay_test.dart
//   UPDATE_CORPUS=1 ...   writes expected.json for cases that lack one
//                         (or rewrites all, with UPDATE_CORPUS=all)

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_protocol/openstrap_protocol.dart' as proto;

import 'corpus/replay.dart';

// One public v24 record from edge's own tests (test/gen4_skin_temp_cand_test.dart),
// used only to prove the harness itself works when no corpus is present.
const _v24 =
    '2f1805f13ced01c261d2698848805454016202d802f5010000000000609f0fff80de233d'
    '3dda19be5c87a9be7b14803f0020dc463dda19be5c87a9be7b14803f16028402bc028602'
    '5e01000b010c020c0000000000370001510c000000000000';

void main() {
  group('harness', () {
    // A frame split into 20-byte notifications, the way the strap sends it.
    List<String> notify(String innerHex) {
      final frame = proto.buildFrame(proto.hexToBytes(innerHex));
      final out = <String>[];
      for (var i = 0; i < frame.length; i += 20) {
        final end = i + 20 < frame.length ? i + 20 : frame.length;
        out.add(frame
            .sublist(i, end)
            .map((v) => v.toRadixString(16).padLeft(2, '0'))
            .join());
      }
      return out;
    }

    test('one framed v24 record decodes to one 1 Hz row', () {
      final lines = ['# comment', '', ...notify(_v24).map((h) => '1000 $h')];
      final s = replay(readNotifications(lines.join('\n')));
      expect(s['frames'], 1);
      expect(s['valid_frames'], 1);
      expect(s['lost_frames'], 0);
      expect(s['records'], 1);
      expect(s['ts_first'], s['ts_last']);
      expect(s['substrate_sha256'], hasLength(64));
    });

    test('a corrupted notification is a lost frame, not a record', () {
      final n = notify(_v24);
      final bad = n[1].replaceRange(0, 2, n[1].startsWith('00') ? '01' : '00');
      final s = replay(readNotifications([n[0], bad, ...n.skip(2)].join('\n')));
      expect(s['valid_frames'], 0);
      expect(s['records'], 0);
    });

    test('replay is deterministic', () {
      final n = readNotifications(notify(_v24).join('\n'));
      expect(replay(n), replay(n));
    });
  });

  final corpus = findCorpus();
  if (corpus == null) {
    test('corpus replay', () {},
        skip: 'no corpus: set MONOLITH_CORPUS or check out ../Monolith-corpus');
    return;
  }
  final update = Platform.environment['UPDATE_CORPUS'];
  final cases = Directory('${corpus.path}/cases')
      .listSync()
      .whereType<Directory>()
      .where((d) => File('${d.path}/notifications.hex').existsSync())
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  test('corpus has at least one case', () => expect(cases, isNotEmpty));

  for (final c in cases) {
    final name = c.uri.pathSegments.where((s) => s.isNotEmpty).last;
    test('replay $name', () {
      final got = replay(readNotifications(
          File('${c.path}/notifications.hex').readAsStringSync()));
      final file = File('${c.path}/expected.json');
      if (update == 'all' || (update == '1' && !file.existsSync())) {
        file.writeAsStringSync(
            '${const JsonEncoder.withIndent('  ').convert(got)}\n');
        return;
      }
      expect(file.existsSync(), isTrue,
          reason: 'no expected.json: run once with UPDATE_CORPUS=1');
      final want = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      expect(got, want);
      expect(got['records'], greaterThan(0),
          reason: 'a capture that decodes to nothing pins nothing');
    });
  }
}
