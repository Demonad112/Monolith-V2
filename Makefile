# SPDX-License-Identifier: AGPL-3.0-only
# Monolith developer commands. Flavour builds need Phase 1 (android/app/monolith.gradle).
FLAVOR ?= monolith
APP_ID ?= dev.monolith_v2.strap
APK_DIR := build/app/outputs/flutter-apk

.PHONY: get guards analyze test test-overlay apk apk-debug install report sync sync-dry logs soak-setup soak-pull

get:
	flutter pub get

guards:
	bash monolith/scripts/check-hooks.sh
	bash monolith/scripts/check-licence.sh
	@if [ -f .github/scripts/check_sibling_pins.sh ]; then bash .github/scripts/check_sibling_pins.sh; fi

analyze:
	flutter analyze

test-overlay:
	@if [ -d test/monolith ]; then flutter test --concurrency=1 test/monolith; else echo "No overlay tests yet."; fi

# Edge's whole suite, one file at a time (as edge's CI does). Slow: CI shards it 6 ways.
test:
	bash .github/scripts/test_shard.sh 0 1

# Signed with the committed personal key (android/app/monolith-personal.jks, ADR 0005),
# same as CI, so it installs over any earlier build.
apk:
	flutter build apk --flavor $(FLAVOR) --release --target-platform android-arm64

apk-debug:
	flutter build apk --flavor $(FLAVOR) --debug --target-platform android-arm64

install:
	adb install -r "$$(ls -t $(APK_DIR)/app-$(FLAVOR)-*.apk | head -1)"

report:
	bash monolith/scripts/apk-report.sh "$$(ls -t $(APK_DIR)/app-$(FLAVOR)-*.apk | head -1)"

sync:
	bash monolith/scripts/sync-upstream.sh

# Preview the next sync straight from OpenStrap/edge, before syncing the fork.
sync-dry:
	bash monolith/scripts/sync-upstream.sh --dry-run --url https://github.com/OpenStrap/edge.git

logs:
	adb logcat | grep -iE "flutter|edge|monolith"

# Gate 4 morning pull (PC, phone on USB): diag files, dumpsys and logcat into
# ~/monolith-soak/<date>/ plus a SOAK_LOG.md row. NIGHT=3 fills the night column.
soak-setup:
	bash monolith/scripts/soak-pull.sh --setup

soak-pull:
	bash monolith/scripts/soak-pull.sh $(if $(NIGHT),--night $(NIGHT))
