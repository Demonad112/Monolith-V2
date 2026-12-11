<!-- SPDX-License-Identifier: AGPL-3.0-only -->
# ADR 0006: Tasker action on the plain plugin protocol, no plugin library

Status: accepted, 2026-12-11

## Decision
N6's Tasker action "Monolith: get metrics" is about 150 lines of flavour Kotlin
(`android/app/src/monolith/kotlin/.../MonolithTasker.kt`, `MetricsFeed.kt`) on
the Locale/Tasker plugin protocol: an edit activity reached through an
activity-alias, and a `FIRE_SETTING` receiver that answers synchronously in the
ordered broadcast's result extras (or, if Tasker sends it unordered, through
Tasker's explicit completion intent). PLAN Phase 5 named joaomgcd's Tasker
Plugin Library (`com.joaomgcd:taskerpluginlibrary:0.4.10`, last released
2023-10); it is not used.

## Why
The library's manifest adds, always on and exported:
- a `specialUse` foreground service (`IntentServiceAction`) plus the
  `FOREGROUND_SERVICE_SPECIAL_USE` permission, and a notification on every run
  when Tasker starts it in the foreground;
- condition components (`QUERY_CONDITION`) this app doesn't need.

Those components would be callable whether or not the user opted in, which
breaks the opt-in rule (CLAUDE.md, Privacy). Hand-rolled, the only two entry
points ship `android:enabled="false"` and are switched on together from
Monolith settings with `PackageManager.setComponentEnabledSetting`. Reading two
SharedPreferences files is fast enough to finish inside `onReceive`, so nothing
needs a service. No new Gradle dependency, no new permission.

## Accepted limits
- While switched on, any installed app that speaks the plugin protocol can call
  the receiver and read the values it returns (Android gives a receiver no
  trustworthy caller identity). Values still go only to that caller, never to an
  implicit broadcast. Off means off: the components don't exist to callers.
- Protocol constants are re-typed from Tasker's public plugin docs; if Tasker
  ever changes the protocol, this code changes by hand.
