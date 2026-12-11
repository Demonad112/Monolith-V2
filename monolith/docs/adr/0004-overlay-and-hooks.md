# ADR 0004: Overlay layout, hooks and a separate overlay database

Status: accepted, 2026-12-11

## Decision
- One Gradle product flavour, `monolith`, defined in `android/app/monolith.gradle`
  (Groovy, applied from edge's `build.gradle.kts` by one hook line). Flavour
  resources, manifest and Kotlin live in `android/app/src/monolith/`. The flavour
  manifest outranks main, so `tools:node="remove"` trims edge's permissions
  without editing edge's manifest.
- Dart overlay in `lib/monolith/`, switched on by `appFlavor == 'monolith'`, so
  `flutter test` (no flavour) runs edge's behaviour unchanged.
- Edits to edge files are hooks: minimal, marked `MONOLITH-HOOK(<id>)`, listed
  in `monolith/hooks.allowlist`. CI fails on anything else.
- Overlay tables live in their own SQLite file, `monolith.db`, with their own
  additive migration ladder. The spec put them in edge's database with a
  `mono_` prefix; a separate file means edge's schema ladder, its
  `_repairOpenSchema`, its restore merge and its pruning can never touch them,
  and no hook into `db.dart` (an edge hotspot) is needed.

## Consequences
- Edge's whole-database export and restore don't include `monolith.db`. The raw
  export manifest and the settings screen carry what matters from it.
- A new Dart package for the overlay needs its own ADR; prefer what edge already
  depends on (`archive`, `crypto`, `sqflite`, `path_provider`, ...).
