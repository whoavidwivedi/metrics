CONFIG ?= release
APP = build/Metrics.app
BIN = .build/universal/Metrics
ARCHS ?= arm64 x86_64

.PHONY: all build icon bundle run snapshot package clean

all: bundle

build:
	@chmod +x scripts/build-universal.sh
	@scripts/build-universal.sh $(CONFIG) "$(ARCHS)"

icon:
	@mkdir -p build
	@swift Tools/GenerateIcon.swift
	@iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
	@echo "Built build/AppIcon.icns"

bundle: build icon
	@chmod +x scripts/build-app.sh
	@scripts/build-app.sh

run: bundle
	@open "$(APP)"

snapshot: build
	@mkdir -p build
	@$(BIN) --snapshot build/snapshot.png
	@sleep 4
	@$(BIN) --snapshot build/popover.png --popover
	@sleep 4
	@echo "Wrote build/snapshot.png and build/popover.png"

package: bundle
	@mkdir -p dist
	@scripts/package-release.sh "$(APP)" "$$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$(APP)/Contents/Info.plist")" dist

clean:
	rm -rf .build build
