// SPDX-License-Identifier: AGPL-3.0-only
//
// Warnings on Today. Placed by one hook in edge's home_screen.dart; renders
// nothing outside the Monolith flavour or when no warning is active.

import 'package:flutter/material.dart';

import '../../ui2/grammar.dart';
import '../../ui2/profile/profile.dart' show goto;
import '../../ui2/theme.dart';
import '../config.dart';
import '../firmware_watch.dart';
import '../background/drain_watch.dart' show kDrainStaleAfter;
import '../status.dart';
import 'monolith_settings.dart';

/// The banner texts for [s], most urgent first. Pure, for tests.
List<(String title, String body)> bannerTexts(MonolithStatus s) => [
      if (s.whoopInstalled)
        (
          'Uninstall the official WHOOP app',
          'It can update the strap\'s firmware, and no downgrade is known.',
        ),
      if (s.drain.stale)
        (
          'Strap hasn\'t synced for over ${kDrainStaleAfter.inHours} hours',
          'Android may have stopped background sync. Tap to see what is '
              'blocking it.',
        ),
      if (s.failingChecks.isNotEmpty)
        (
          'Background sync at risk',
          '${s.failingChecks.map((c) => c.title).join('. ')}. Tap to fix.',
        ),
      if (s.firmwareChange case final f?)
        (
          'Strap firmware changed',
          '${FirmwareWatch.short(f.from)} to ${FirmwareWatch.short(f.to)}. '
              'Monolith never updates firmware.',
        ),
      if (s.exportAtRisk.isNotEmpty)
        (
          'Raw data about to be pruned',
          '${s.exportAtRisk.join(', ')} not exported yet. Export it now.',
        ),
      if (s.exportAtRisk.isEmpty && s.exportError != null)
        ('Raw export failed', s.exportError!),
    ];

class MonolithBanners extends StatelessWidget {
  const MonolithBanners({super.key});

  @override
  Widget build(BuildContext context) {
    if (!MonolithConfig.active) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: MonolithStatus.instance,
      builder: (c, _) {
        final texts = bannerTexts(MonolithStatus.instance);
        if (texts.isEmpty) return const SizedBox.shrink();
        final p = P.of(c);
        return Padding(
          padding: const EdgeInsets.only(top: S.x3),
          child: Column(children: [
            for (final (title, body) in texts)
              Padding(
                padding: const EdgeInsets.only(bottom: S.x2),
                child: Surface(
                  color: p.wash(C.red),
                  semanticLabel: '$title. $body',
                  onTap: () => goto(c, const MonolithSettings()),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: F.body.copyWith(color: p.on(C.red))),
                      const SizedBox(height: S.x1),
                      Text(body, style: F.cap.copyWith(color: p.ink2)),
                    ],
                  ),
                ),
              ),
          ]),
        );
      },
    );
  }
}
