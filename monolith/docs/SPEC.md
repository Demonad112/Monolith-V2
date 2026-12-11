# WHOOP 4.0 Android app spec (OpenStrap-based)

> Exported from the Claude Doc of the same name on 2026-12-11. Where this spec and
> `PLAN.md` or the ADRs differ, the later documents win; see the addendum at the end.

Dec 11, 2026 · @Addy

Build the app as a downstream fork of [OpenStrap/edge](https://github.com/OpenStrap/edge) with a thin Android-only, WHOOP 4.0-first layer on top. Edge already does about 90% of what this app needs, so the work is trimming, hardening on your phone, and a short list of new features, not a new app.

## Goals and non-goals

**Goals**

- Read a WHOOP 4.0 strap on Android with no WHOOP account or subscription: live HR, history drain, sleep, strain, recovery, HRV.
- Keep every byte and every score on the phone, with no telemetry compiled in.
- Stay rebaseable on upstream edge, protocol and analytics so their fixes keep flowing in.
- Run reliably in the background on a Samsung Galaxy S23 Ultra without daily babysitting.
- Get your numbers out: Health Connect, files, and a home-screen widget feed (KWGT via Tasker).

**Non-goals**

- iOS, watchOS, macOS.
- WHOOP 5.0 / MG, Oura, Polar, Garmin and other devices (code stays, hidden from the UI).
- Matching WHOOP's proprietary scores. Analytics are published methods and will differ.
- Any server, account or cloud sync in version 1.
- Medical claims. SpO2 and skin temperature stay relative-only.
- Play Store listing in version 1.

## Target device and Android versions

The primary device is a Samsung Galaxy S23 Ultra on current One UI; every BLE and background change is signed off on that phone with a real WHOOP 4.0.

| Setting | Value | Why |
| --- | --- | --- |
| minSdk | 26 (Android 8.0) | Inherited from edge; Health Connect needs API 26 |
| Full background reliability | API 31+ (Android 12) | CompanionDeviceManager presence relaunch only exists from 31 |
| targetSdk | Flutter default for the pinned SDK | Inherited from edge; keeps Android 14+ foreground-service type rules in force |
| Flutter | 3.41.6 | The version edge's CI builds with; newer 3.x isn't supported upstream yet |
| Strap | WHOOP 4.0, firmware as it is today | Never reconnect it to the official WHOOP app, which can push firmware |

On Android 8 to 11 the app still works, but a process kill can mean no background sync until the app is opened again.

## Source repos

OpenStrap is the main source; noop contributes facts from its docs, never code. Commits below are the ones read for this spec.

| Repo | Commit read | Licence | Role in this app |
| --- | --- | --- | --- |
| [OpenStrap/edge](https://github.com/OpenStrap/edge) | 06a0335, 2026-12-10 (v0.13.0+83) | AGPL-3.0 | The app itself: BLE engine, SQLite store, background sync, UI, Health Connect. Forked. |
| [OpenStrap/protocol](https://github.com/OpenStrap/protocol) | c8f2d79, 2026-12-08 | AGPL-3.0 | Pure-Dart decoders: framing, CRC, R24 1 Hz record, R-R, commands. Git dependency pinned to a SHA. |
| [OpenStrap/analytics](https://github.com/OpenStrap/analytics) | e3836c2, 2026-12-09 | AGPL-3.0 | Deterministic scoring with citations (sleep staging, strain, recovery, HRV, respiration). Git dependency pinned to a SHA. |
| [OpenStrap/research](https://github.com/OpenStrap/research) | c6be09c, 2026-08-30 | MIT | Python bench client: scan, sync, live, replay, decode. Used for testing, not shipped. |
| [ryanbr/noop](https://github.com/ryanbr/noop) | docs only | PolyForm Noncommercial | Protocol reference (docs/PROTOCOL\_WHOOP4.md, PROTOCOL\_SENSORS.md). Read, re-implement in Dart, test. |

Not used: OpenStrap/backend (optional Cloudflare worker) and OpenStrap/icons (no licence).

## Architecture

The pipeline is edge's own: strap, BLE engine, protocol decoder, SQLite, analytics, UI. This app keeps that pipeline untouched and adds an overlay layer at the edges (build flavour, Android services, exports), so upstream rebases touch as little of our code as possible.

```mermaid
flowchart LR
  strap["WHOOP 4.0 strap"] -->|BLE| ble["edge BLE engine<br/>ble_engine.dart"]
  ble --> proto["openstrap_protocol<br/>(pinned SHA)"]
  proto --> db[("edge SQLite<br/>decoded_onehz, decoded_rr, events")]
  db --> ana["openstrap_analytics<br/>(pinned SHA)"]
  ana --> derived[("day_result, metric_series")]
  derived --> ui["edge ui2 screens"]
  derived --> hc["Health Connect"]
  subgraph overlay["Monolith overlay (new)"]
    flav["monolith flavour<br/>4.0-only, no Firebase, trimmed permissions"]
    batt["One UI battery checks"]
    raw["raw CSV export"]
    guard["WHOOP app guard, firmware alert"]
    tasker["Tasker/KWGT query"]
  end
  db -.read.-> raw
  derived -.read.-> tasker
  ble -.hello hook.-> guard
```

The left column is edge, untouched; only the shaded overlay is new code, and it reads from SQLite and analytics rather than changing them.

- **BLE layer.** Edge's `ble_engine.dart` (about 10.8k lines) runs connect, bond, MTU, SET\_CLOCK, history drain and live streams over flutter\_blue\_plus. Every batch is written to SQLite before it is ACKed, so a crash mid-sync loses nothing. Keep as is; changes go upstream.
- **Protocol.** `openstrap_protocol` decodes 0xAA frames (CRC8 length, CRC32 payload), the R24 1 Hz record (HR, 0-4 R-R intervals, accel, raw optical ADCs) and events. Pinned to a commit SHA, bumped on purpose.
- **Analytics.** `openstrap_analytics` turns the 1 Hz substrate into `Metric<T>` values that carry confidence, a tier (auth, high, estimate, relative) and a reason when absent. Runs on-device in edge's derivation engine; results are versioned so an algorithm bump never overwrites old days silently.
- **Storage.** sqflite database in app-private storage (`lib/data/db.dart`), with raw archive, decoded 1 Hz and R-R tables, derived days, sessions and a sync ledger. Scheduled local backups to a folder you pick.
- **Background service.** `EdgeTrackingService`, a sticky foreground service of type connectedDevice (plus location during GPS workouts), a 15-minute WorkManager watchdog, a boot receiver, and CompanionDeviceManager presence so Android 12+ relaunches the service when the strap comes back into range.
- **Overlay (new).** A `monolith` product flavour: 4.0-only device list, no Firebase, trimmed permissions, Samsung battery checks, the Tasker/KWGT metrics query, raw export and the WHOOP-app guard. Lives in its own Dart and Kotlin folders, wired in through a handful of hooks.
- **UI.** Edge's `ui2` screens (Today, Sleep, Health, Activity, Profile), rebranded. No redesign in version 1.

### Android background constraints

- Android 12+ blocks starting a foreground service from the background. The CompanionDeviceManager association is what exempts the app, so pairing must complete the association step.
- Android 14+ requires the declared foreground-service type at start. Keep `connectedDevice`, and keep edge's sticky flag that re-adds `location` during a live GPS workout.
- Samsung One UI adds its own app killer. The app must sit under Battery > Unrestricted and stay off the Sleeping apps and Deep sleeping apps lists; the overlay checks this at onboarding and on every app open (see Features).

## Features

Edge already ships every core feature; the new work is ten items, most of them small. IDs N1 to N10 are referenced in the build plan.

**From OpenStrap, kept as is**

| Area | What edge provides today |
| --- | --- |
| Strap link | Pairing, clock set, history drain with ACK and checkpoints, live HR and R-R, battery, wrist and charge events |
| Health metrics | Sleep staging, recovery/readiness, strain (0-21, scored against your own quiet waking HR, needs 3 days), nightly RMSSD, resting HR, respiration, stress, HRV spot check, VO2max estimate, breathing coherence |
| Activity | Auto-detected workouts, live workouts with GPS, editable HR zones, interval plans that buzz the strap, ghost run |
| Strap control | Smart alarm with wake window, haptic buzz, Tasker buzz action with per-install token |
| Data out | Health Connect write (sleep, RHR, HRV, respiration, energy, workouts), whole-database SQLite export, CSV of derived tables, GPX and TCX, scheduled folder backups |
| Data in | WHOOP account export import, noop backup import, journal and lab CSV import |
| Other | Trends, journal correlations, weekly recap, home-screen widgets, deterministic coach |

**New in this app**

| ID | Feature | Size | Notes |
| --- | --- | --- | --- |
| N1 | Rebrand: new name, icon, applicationId | S | Required by OpenStrap's TRADEMARKS.md for any distributed fork |
| N2 | WHOOP 4.0-only device list | S | Hide other adapters behind a flavour flag; don't delete code |
| N3 | No-Google build | M | Drop Firebase Crashlytics, Performance and Analytics; start from edge's drafted docs/fdroid recipe |
| N4 | Permission trim | S | Remove OTA install, calendar, notification listener and camera if their features are hidden |
| N5 | One UI battery hardening | M | Check Unrestricted battery and the Sleeping apps lists, deep-link to fix, warn when the last drain is older than 6 hours |
| N6 | Tasker/KWGT metrics query | M | Opt-in Tasker plugin action that returns today's scores as variables, each with a status (ok, absent plus reason) |
| N7 | Raw data export | S | Zip of decoded 1 Hz, R-R and events as CSV per day, plus a manifest |
| N8 | WHOOP app guard | S | Warn if the official WHOOP app is installed, using a package-specific queries entry |
| N9 | Firmware change alert | S | Record the strap's firmware from HELLO and alert on any change |
| N10 | Capture regression corpus | M | Real-strap captures replayed in CI through protocol and analytics |

N6 exists because edge deliberately sends no scores in its broadcasts: an implicit broadcast is readable by every app, and a bare 0 can't say whether a score was low or missing. A query that only Tasker can call, with a status per value, solves both. KWGT then reads the Tasker variables through its Tasker integration.

## Data model

Edge's SQLite schema (about 60 tables in `lib/data/db.dart`) is the data model; this app adds two small tables of its own and never alters edge's. Keeping our tables separate and prefixed means upstream migrations can't collide with ours.

**Edge tables this app reads most**

| Table | Key | Holds |
| --- | --- | --- |
| raw\_archive | device\_id, hex | Raw frames that failed or need re-decode, with packet type and reason |
| decoded\_onehz | device\_id, ts\_ms | One row per second of wear: counter, HR, accel x/y/z, raw red/IR, skin-temp and ambient ADCs |
| decoded\_rr | device\_id, ts\_ms, beat\_index | Beat-to-beat intervals (rr\_ms) with their own timestamps |
| events | device\_id, hex | Strap events (wrist on/off, charging, battery, double tap) |
| derived\_day | date | Day result as JSON plus rhr, rmssd, readiness and the algorithm version that made it |
| sessions | id | Workouts and sleep sessions: start, end, type, strain, max HR, zone minutes |
| sync\_ledger | chunk\_id | Each drained chunk's status and ACK time, so a sync can resume |

**New tables (overlay)**

| Table | Columns | Used by |
| --- | --- | --- |
| mono\_firmware\_log | seen\_at, device\_id, firmware, hello\_hex | N9: one row whenever the strap reports a firmware string not seen before |
| mono\_export\_log | exported\_at, kind, path, from\_ts, to\_ts, rows, sha256 | N7: an audit trail of every raw export, with a hash of the zip |

The Tasker/KWGT query (N6) reads `derived_day` live and stores nothing. Absent values stay absent: the query returns an empty value and a reason, never 0.

## Export options

Five ways out already exist in edge; this app adds raw CSV (N7) and the Tasker/KWGT query (N6). Nothing leaves the phone unless you start it.

| Export | Format | Contents | Source |
| --- | --- | --- | --- |
| Whole database | SQLite file | Everything, raw rows included; restores onto another phone | Edge |
| Derived CSV | CSV per table | Daily scores, sleep, workouts; empty field where a metric is absent, never 0; no raw sensor rows or GPS | Edge |
| Health Connect | Native records | Sleep stages, resting HR, HRV, respiratory rate, active energy, workouts; idempotent re-writes | Edge |
| Workouts | GPX, TCX | Routes and HR per workout | Edge |
| Scheduled backup | File to a folder you pick; passphrase encryption optional | Whole database, on a schedule, run when the app opens | Edge |
| Raw CSV (N7) | Zip: one folder per day with onehz.csv, rr.csv, events.csv, plus manifest.json | Decoded 1 Hz rows, R-R beats, events. Manifest lists strap firmware, protocol and analytics commits, algorithm version, row counts and SHA-256 per file | New |
| Tasker/KWGT (N6) | Tasker variables | Today's recovery, strain, sleep hours, RMSSD, resting HR, strap battery, last sync; each with a status | New |

Timestamps in raw CSV are UTC epoch milliseconds with a separate ISO 8601 column in the phone's zone, so files sort and join cleanly in pandas or DuckDB.

## Licensing obligations

The combined app is AGPL-3.0, because edge, protocol and analytics all moved from MIT to AGPL on 2026-10-10. For personal use on your own phone, AGPL asks nothing of you; the duties start the moment you give the APK to anyone else.

- **Personal use.** Building it and running it on your own S23 Ultra triggers no source-sharing duty. A private GitHub repo is fine.
- **Giving the APK to anyone (clients, friends, a store).** Offer the complete corresponding source of the exact build, under AGPL-3.0, with your changes. Simplest way: a public repo, tagged per release, linked from the app's About screen.
- **Network use.** If you ever add a server that users interact with and that runs modified AGPL code, its source must be offered to those users too.
- **Commercial use.** Allowed, including charging for it or bundling it into a managed-IT service. You can't make it closed-source or add terms that restrict users beyond AGPL.
- **Keep notices.** Keep LICENSE, NOTICE and NOTICE.md, mark modified files, and add your own copyright line for your changes.
- **Trademarks.** The name must not contain "OpenStrap" or be confusable with it, and the OpenStrap logo and icon must be replaced. "Based on OpenStrap" with a link is fine. Don't use WHOOP's marks beyond saying which strap it works with.
- **noop.** Its code is PolyForm Noncommercial and can't be mixed into an AGPL app. Facts read from its protocol docs are not copyrightable; re-implement them in your own words and code, and credit the source in a comment.
- **research.** MIT; copy freely, keep its notice.
- **Data files.** Edge's exercise library carries CC BY-SA 3.0/4.0 and CC0 rows with their own terms (NOTICE.md); keep the attribution if you keep the library.
- **MIT escape hatch.** Copies of all three repos at or before the 2026-10-10 relicensing commits stay MIT. Only worth it if you need a closed-source app, and it costs two months of upstream fixes.

## Testing

Upstream's suites run unchanged on every build; our tests cover only the overlay and a regression corpus of real captures from your strap. No emulator can stand in for the radio, so every BLE-adjacent change ends with a night on a real WHOOP 4.0.

| Layer | Tool | What it proves | When |
| --- | --- | --- | --- |
| Upstream unit tests | `flutter test` (edge 936 files), `dart test` in protocol and analytics | Our fork didn't break edge's own invariants (ACK-after-commit, absence never 0, decode bounds) | Every push |
| Overlay unit tests | `flutter test` under `test/monolith/` | N5 to N9 logic: feed statuses, export manifest and hashes, firmware-change detection | Every push |
| Protocol bench | research `selftest`, `decode`, `replay` | Framing and CRCs on a laptop with no hardware | Every protocol bump |
| Strap captures (N10) | research `sync` and `live` on Linux with bleak, saved to `corpus/` | Real 4.0 frames from your firmware, replayed through protocol and analytics with expected outputs checked in | Monthly, and after any firmware change |
| DB soak | Edge's nightly `soak.yml` (simulated days, gen4 matrix) | Database growth and load time over 30 to 730 days of history | Nightly |
| Device soak | S23 Ultra plus strap, 7 nights | Overnight drain completes without opening the app; no gap over 6 hours; battery cost per day | Before each release |

Two cautions from the research client's README: `live --force-optical` can leave the strap's LED stuck on (fix with `off` or `reboot`), and its event codes are partly community guesses, so treat a decode mismatch as a question, not a bug.

## Risks

The biggest risk is outside the code: a WHOOP firmware update could lock the strap the way 50.43.x reportedly locked some 5.0 and MG bands. Everything else is manageable with the plan below.

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Strap firmware update via the official WHOOP app | High: could change records or withhold data; no known downgrade | Never pair with the WHOOP app again; N8 warns if it's installed; N9 alerts on any firmware change |
| Signed-token lockout spreads to 4.0 | High: data withheld after connect; OpenStrap can't mint tokens | Not reported for 4.0 as of edge's 2026-11-09 check; watch edge issues; keep raw exports current |
| One UI kills the background service | Medium: gaps in overnight data | N5 checks, CompanionDeviceManager relaunch, 15-minute watchdog, last-drain warning |
| Upstream churn | Medium: edge moves fast (about 2,900 commits in two months), rebases can conflict | Overlay in its own folders, few hooks, pinned SHAs, rebase monthly |
| Upstream licence or direction change | Low to medium | Fork is AGPL forever at the commits you hold; you can stop rebasing at any time |
| SpO2 and skin temperature read as absolutes | Medium: misleading numbers | Keep analytics' relative tier; both protocol and noop's own sensor doc say the 4.0 fields are raw ADCs, not % or degrees |
| Scores differ from WHOOP's | Low: expectation, not a bug | Say so in onboarding; analytics cites every method |
| Sideloaded APK flagged by Play Protect | Low | Sign with your own release key; keep one key for every update |

## Open questions

Eight choices are yours; the spec assumes the default in each row until you say otherwise.

| # | Question | Default assumed | Why |
| --- | --- | --- | --- |
| 1 | Personal use only, or distributed (clients, friends, a store)? | Personal; private repo | No AGPL source duty until you distribute. Going public later is a tag and a link, not a rewrite |
| 2 | Cloud sync? | None. Scheduled encrypted backup to a folder (for example one Syncthing or Drive syncs) | Keeps the no-server promise; a sync service would add an AGPL network obligation and a security surface |
| 3 | Strip or hide the other devices (5.0, Oura, chest straps)? | Hide behind the flavour flag | Deleting code makes every upstream rebase conflict |
| 4 | Keep any Google pieces (Firebase, ML Kit, Play Services location)? | Drop Firebase; keep Play Services location for GPS workouts | Firebase is off by default upstream anyway; location without Play Services needs testing |
| 5 | Keep the BYOK AI coach? | Hidden | It sends data to a provider you configure; not needed for version 1 |
| 6 | Show SpO2 and skin temperature at all? | Relative trend only, as analytics does | The 4.0 fields aren't calibrated |
| 7 | In-app updates? | Off; you sideload signed APKs | Removes REQUEST\_INSTALL\_PACKAGES and the OTA download path |
| 8 | App name? | Working name "Monolith" | Must not contain or resemble "OpenStrap" |

One fact to confirm before N8: the official WHOOP Android package name, so the guard queries the right package.

## Build plan

Five phases, each ending in a gate you can check on your own phone. Phase 1 alone gets you a working, private WHOOP 4.0 app; everything after it is polish and safety.

1. **Fork and build.** Fork edge (private), pin protocol and analytics at the commits read here, build with Flutter 3.41.6, install on the S23 Ultra, pair the strap. Add the `monolith` flavour skeleton and `test/monolith/`.
   - Gate: a full overnight drain lands and the Today screen shows sleep and HRV.
2. **Make it yours.** N1 rebrand and new applicationId, N2 4.0-only device list, N3 no-Firebase build, N4 permission trim, N7 raw CSV export, N8 WHOOP app guard, N9 firmware change alert.
   - Gate: upstream tests and overlay tests green; `aapt dump permissions` shows only what the kept features need; a raw export opens in DuckDB with matching row counts.
3. **Background on One UI.** N5 battery checks, last-drain warning, then the 7-night device soak.
   - Gate: 7 nights with no gap over 6 hours and no manual app opens.
4. **Widget feed.** N6 Tasker plugin query, then a KWGT layout reading its variables; absent values shown as a dash with the reason.
   - Gate: the widget updates after each sync and never shows 0 for a missing score.
5. **Keep it alive.** N10 capture corpus in CI, a monthly rebase on edge main, SHA bumps for protocol and analytics only after the corpus replays clean.
   - Gate: one full rebase cycle completed without touching edge's own files outside the hooks.

If you later decide to distribute (open question 1), add one step after phase 3: publish the repo, tag the release, and link the source from the About screen.


## Addendum (2026-12-11, from reading the Demonad112/Edge fork at 06a0335)

These facts came from the code after the spec was written. `PLAN.md` already uses them.

- **Upstream model.** Edge is merged into Monolith-V2 at the repo root with full history, not forked separately or added as a subtree (ADR 0001). The `monolith` flavour is the overlay (ADR 0004).
- **Pins.** Edge pins protocol at `d05b4df` and analytics at `e3836c2`. The protocol commit in the table above (`c8f2d79`) was protocol's head, not edge's pin. Keep edge's pins.
- **Raw retention.** Edge keeps decoded 1 Hz and R-R rows only 5 days (`rawRetentionDays` in `lib/compute/derivation_engine.dart`), so N7 runs automatically every day.
- **N9 firmware source.** The 4.0 HELLO reply (`GET_HELLO_HARVARD`) carries a 64-character firmware build hash that protocol parses as `HelloInfo.commit`. Edge records firmware only for 5.0/MG, so N9 records the 4.0 value through one hook in the gen4 HELLO branch.
- **N8 package.** The official WHOOP Android app is `com.whoop.android` (its Google Play listing id).
- **Overlay tables.** `mono_firmware_log` and `mono_export_log` live in a separate `monolith.db`, not in edge's database (ADR 0004).
- **N3 recipe.** Edge maintains its own no-Firebase recipe in `docs/fdroid/`; Monolith reuses it (`monolith/scripts/apply-no-firebase.sh`).
- **OTA.** Edge's in-app update is already off unless built with `ENABLE_SIDELOAD_OTA=true`; N4 removes the permission and receiver too.
- **N6 source.** Edge's widget snapshot (HomeWidget preferences, including a reason per ring) is the first choice for the Tasker query, so it works without starting Flutter.
- **N1 scope.** Identity and icon in Phase 1. The full sweep of user-visible "OpenStrap" strings (about 29 in `app_en.arb`, about 56 Dart literals) waits until the APK is distributed, when the trademark policy starts to apply.
