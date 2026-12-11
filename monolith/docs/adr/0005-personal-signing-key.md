<!-- SPDX-License-Identifier: AGPL-3.0-only -->
# ADR 0005: Personal signing key committed to the repo

Status: accepted, 2026-12-11

## Decision
Monolith is for Addy's own phone only. One personal signing key is committed on
purpose at `android/app/monolith-personal.jks` (RSA 4096, validity 10000 days,
alias `monolith`, passwords `monolith-personal`, which are not secrets).
`android/app/monolith.gradle` signs every build type with it. CI and the release
workflow need no secrets; this replaces the `MONOLITH_KEYSTORE_B64` /
`ANDROID_KEYSTORE_*` route in the original plan.

Certificate SHA-256:
`19:B7:A5:16:D8:C0:78:18:82:D9:5B:19:E0:18:10:7A:D3:43:1F:42:0B:E3:2E:58:5F:11:C0:72:AE:47:A9:6B`

## Why
Every APK, from any machine or CI run, gets the same signature and installs over
the last one with `adb install -r`. `allowBackup=false` means a signature change
forces an uninstall and loses the database, so one stable key matters more than
a secret one. Secrets add setup and a way to lose the key.

## Accepted risk
The repo is public, so the private key is public. Anyone can build an APK that
Android accepts as an update to `dev.monolith_v2.strap`. That matters only if a
foreign APK gets installed on the phone, so: install only APKs built from this
repo (locally or by its CI), never from elsewhere. The key protects no other app
or account.

## Rotate before sharing
If the APK is ever given to anyone, or the app must be trusted beyond Addy's own
phone, first rotate to a private key kept out of the repo (back to the secrets
route): export the database, uninstall, install the newly signed build, import.
(APK Signature Scheme v3 rotation would avoid the uninstall, but a lineage signed
by a public key proves nothing.) Then delete this ADR's key from the tree; it
stays in history, which is why it is never reused.
