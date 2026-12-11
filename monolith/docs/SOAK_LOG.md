<!-- SPDX-License-Identifier: AGPL-3.0-only -->
# Soak log (Gate 4)

One row each morning for 7 consecutive nights. No manual app opens during the
soak. Pass: no gap over 6 hours on any night, and every check on Settings >
Monolith > Background sync green (Samsung sleeping apps is a manual row).

Where each column comes from:
- **Last drain, Longest gap:** Settings > Monolith > Background sync.
- **Phone batt used:** Settings > Battery > Monolith, last 24 h.
- **Strap batt:** Today or the device page.
- **Bucket:** `adb shell am get-standby-bucket dev.monolith_v2.strap`
  (10 active, 20 working set, 30 frequent, 40 rare, 45 restricted).

No biometric values in this file: the repo is public.

| Night | Date | Last drain (local) | Longest gap | Phone batt used | Strap batt | Bucket | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | | | | | | | |
| 2 | | | | | | | |
| 3 | | | | | | | |
| 4 | | | | | | | |
| 5 | | | | | | | |
| 6 | | | | | | | |
| 7 | | | | | | | |
