# Monolith

A personal, local-first WHOOP 4.0 app for Android. No account, no subscription,
no cloud: the strap's data is decoded, scored and kept on the phone.

Monolith is based on [OpenStrap](https://github.com/OpenStrap) edge and is
licensed under the GNU Affero General Public License v3.0 (see `LICENSE`,
`NOTICE`, `NOTICE.md`). It is not affiliated with, endorsed by or supported by
OpenStrap or WHOOP. WHOOP is a trademark of its owner and is used here only to
say which strap the app works with.

- Build plan: `monolith/docs/PLAN.md`
- Progress: `monolith/docs/STATUS.md`
- Spec: `monolith/docs/SPEC.md`
- Decisions: `monolith/docs/adr/`
- Working rules for Claude Code: `CLAUDE.md`

Build: Flutter 3.41.6, JDK 17, `flutter build apk --flavor monolith --release`
(or `make apk`).
