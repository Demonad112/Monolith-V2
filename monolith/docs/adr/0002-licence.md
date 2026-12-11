# ADR 0002: Licence and sources

Status: accepted, 2026-12-11

## Decision
- Monolith is AGPL-3.0 (edge, protocol and analytics relicensed MIT → AGPL on
  2026-10-10). New files carry `SPDX-License-Identifier: AGPL-3.0-only`.
- Personal use only for now: building and running it on Addy's phone creates no
  duty to publish source. The repo is public anyway (2026-12-11), which also
  covers that duty for any tagged build.
- If the APK ever goes to anyone else (clients, friends, a store): publish the
  exact source of that build under AGPL-3.0 (public repo at the release tag),
  link it from the About screen, keep LICENSE/NOTICE/NOTICE.md, and complete the
  branding sweep (PLAN "Later"). A network service built on modified AGPL code
  would also have to offer its source to its users.
- noop is PolyForm Noncommercial and incompatible: its code never enters this
  repo. Facts from its docs may be re-implemented with a "facts only" citation.
- OpenStrap/research is MIT: copy with notice. OpenStrap/icons has no licence:
  never ship its assets.
- Trademarks: the app name never contains "OpenStrap"; "Based on OpenStrap" is
  fine. WHOOP is named only to say which strap it works with.

## Enforcement
`monolith/scripts/check-licence.sh` (SPDX headers, no noop text, no copied
upstream images, flavour has its own icon) runs in CI.
