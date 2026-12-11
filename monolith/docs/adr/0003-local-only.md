# ADR 0003: Local only, no cloud sync

Status: accepted, 2026-12-11

## Decision
Version 1 has no server, account or sync service. Data leaves the phone only
when Addy starts it: Health Connect, edge's exports and scheduled backups to a
folder he picks (which Syncthing or Drive may sync), Monolith's raw CSV export,
and the opt-in Tasker plugin.

## Why
Keeps the privacy promise, avoids an AGPL network-service obligation, and adds
no security surface. Edge's backup folder plus Monolith's automatic raw export
already give an off-phone copy.

## Consequences
Overlay code makes no network calls. Firebase is removed (N3). Edge's own opt-in
network features (map tiles, weather, intervals.icu) stay available but off
unless Addy turns them on; revisit if he wants an airplane-mode-grade build.
