// SPDX-License-Identifier: AGPL-3.0-only
//
// Facts about this build that the raw-export manifest records. pubspec.lock is
// not shipped in the APK, so the sibling pins are copied here;
// test/monolith/build_info_test.dart fails when they drift from pubspec.lock
// (for example after an upstream sync moves edge's pins).

/// OpenStrap/protocol commit edge pins (pubspec.lock `resolved-ref`).
const String kProtocolSha = 'd05b4dfb2c23fae2574e31f380ce1aa256efc010';

/// OpenStrap/analytics commit edge pins (pubspec.lock `resolved-ref`).
const String kAnalyticsSha = 'e3836c21cf677ec6610123b387a362be41088505';

/// The applicationId set in android/app/monolith.gradle.
const String kMonolithAppId = 'dev.monolith_v2.strap';
