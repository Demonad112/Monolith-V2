<!-- SPDX-License-Identifier: AGPL-3.0-only -->
# Monolith scores on a KWGT widget (N6)

Monolith hands today's scores to Tasker through one opt-in action; Tasker passes
them to KWGT. Nothing is broadcast: the action returns values only to Tasker
(ADR 0006). Absent stays absent: a value Monolith doesn't have comes back empty,
with `_status` = `absent` and a `_reason`, never 0.

> **Device check pending.** The Tasker and KWGT steps and formulas below follow
> both apps' documented behaviour but haven't been run on the S23 Ultra yet
> (Gate 5). Fix this file if a menu name or formula differs on the phone.

## 1. Switch it on

Monolith > Profile > Settings > Data > **Monolith** > Tasker feed > **Tasker
action** on. Until then Tasker can't list or call the action. Switching it off
removes it again (Tasker then shows the action as missing).

## 2. Variables

Action: **Plugin > Monolith > Monolith: get metrics** (no settings). It sets
these local variables in the task:

| Variable | Value when ok | Source |
| --- | --- | --- |
| `%mono_recovery` | 0 to 100 | Today's recovery (edge's readiness) |
| `%mono_strain` | e.g. `11.5` | Today's strain, one decimal |
| `%mono_sleep_hours` | e.g. `7.53` | Last night asleep, hours, two decimals |
| `%mono_rmssd` | ms | Last night's HRV (RMSSD) |
| `%mono_rhr` | bpm | Last night's resting HR |
| `%mono_strap_battery` | 0 to 100 | Last battery report from the strap |
| `%mono_last_sync` | `2026-12-11T07:42:10-07:00` | Last complete sync, local time |
| `%mono_last_sync_age_min` | whole minutes | Minutes since that sync |

Each also has `%<name>_status` (`ok` or `absent`) and `%<name>_reason`
(empty when ok). Decimals always use a dot.

Reasons you'll see when absent:
- Scores, all at once: "No scores yet: open Monolith once after a sync." (fresh
  install) or "No recent data: nothing has synced for over a day." (snapshot
  over 26 h old, the same rule as Monolith's own widgets, or after "Delete
  everything").
- One score: the same reason the app shows on that ring, e.g. "Calibrating: 3
  of 4 nights." or "Nothing from last night has reached the app yet."
- Recovery and strain: "Hidden: Vitals only is on in Settings."
- Battery: not reported yet, or the last reading is over a day old.
- Last sync: none recorded yet (it's recorded from Monolith's own
  `SYNC_COMPLETE`, so the first one after install or a reboot fills it).

Tasker leaves a variable that comes back empty **unset**, and an unset
`%mono_recovery` in a text field is sent as the literal text `%mono_recovery`.
So always gate on `_status`, as the formulas below do.

## 3. Tasker profile and task

Task **Mono to KWGT**:
1. Plugin > Monolith > *Monolith: get metrics*.
2. For each metric you show, Plugin > KWGT > **Send Variable**:
   Variable name `mono_recovery`, Text `%mono_recovery`. Then the same for
   `mono_recovery_status` (Text `%mono_recovery_status`) and
   `mono_recovery_reason` (Text `%mono_recovery_reason`). Repeat for `strain`,
   `sleep_hours`, `rmssd`, `rhr`, `strap_battery`, `last_sync_age_min`.

Two profiles run it:
- **After a sync:** Event > System > **Intent Received**, Action
  `wtf.openstrap.openstrap_edge.SYNC_COMPLETE`. Monolith sends this after every
  complete strap drain (extras `records`, `at`; no scores).
- **Every 30 minutes:** Time, From 00:00 To 23:59, Repeat every 30 minutes. This
  keeps `last_sync_age_min` moving and turns scores absent once they go stale.

## 4. KWGT formulas

In a KWGT text item (Kustom reads Tasker variables with `br(tasker, name)`):

```
$if(br(tasker, mono_recovery_status)=ok, br(tasker, mono_recovery), "—")$
$if(br(tasker, mono_strain_status)=ok, br(tasker, mono_strain), "—")$
$if(br(tasker, mono_sleep_hours_status)=ok, br(tasker, mono_sleep_hours) + "h", "—")$
$if(br(tasker, mono_rmssd_status)=ok, br(tasker, mono_rmssd) + " ms", "—")$
$if(br(tasker, mono_rhr_status)=ok, br(tasker, mono_rhr) + " bpm", "—")$
$if(br(tasker, mono_strap_battery_status)=ok, br(tasker, mono_strap_battery) + "%", "—")$
```

Reason line under a score (empty when the score is there):

```
$if(br(tasker, mono_recovery_status)=absent, br(tasker, mono_recovery_reason), "")$
```

Sync age, with a warning colour after 6 hours (use as a colour formula):

```
$if(br(tasker, mono_last_sync_age_min_status)=ok & br(tasker, mono_last_sync_age_min) > 360, #FFEF4444, #FF94A3B8)$
```

Before the task has run once, `br(tasker, …)` is empty, so every formula above
shows "—", never 0.

## Gate 5 (device)

- [ ] Switch on in Monolith settings; Tasker lists *Monolith: get metrics*.
      Switch off; Tasker no longer lists it.
- [ ] Run the task by hand; Tasker's variable list shows all 24 `%mono_*`
      values with sensible numbers.
- [ ] After a sync the KWGT widget updates within a minute.
- [ ] With the strap off overnight, the widget shows "—" and the reason, never
      0.
- [ ] Correct any menu name or formula in this file that differs on the phone.
