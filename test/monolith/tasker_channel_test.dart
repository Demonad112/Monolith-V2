// SPDX-License-Identifier: AGPL-3.0-only
//
// N6: the Dart side of the Tasker feed switch. The mapping itself is tested on
// the JVM (android/app/src/testMonolith/.../MetricsFeedTest.kt).

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/monolith/platform/monolith_channels.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() =>
      messenger.setMockMethodCallHandler(MonolithChannels.channel, null));

  test('setTaskerFeed sends the wanted state and returns the native one',
      () async {
    final calls = <MethodCall>[];
    var native = false;
    messenger.setMockMethodCallHandler(MonolithChannels.channel, (c) async {
      calls.add(c);
      if (c.method == 'setTaskerFeed') {
        native = (c.arguments as Map)['enabled'] as bool;
        return native;
      }
      if (c.method == 'taskerFeedEnabled') return native;
      return null;
    });
    expect(await MonolithChannels.taskerFeedEnabled(), isFalse);
    expect(await MonolithChannels.setTaskerFeed(true), isTrue);
    expect(await MonolithChannels.taskerFeedEnabled(), isTrue);
    expect(calls[1].arguments, {'enabled': true});
  });

  test('a channel failure surfaces as an error, not as "off"', () async {
    messenger.setMockMethodCallHandler(MonolithChannels.channel,
        (c) async => throw PlatformException(code: 'monolith'));
    expect(MonolithChannels.taskerFeedEnabled(), throwsA(isA<PlatformException>()));
  });
}
