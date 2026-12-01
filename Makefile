CONFIG ?= release
APP = build/Metrics.app
BIN = .build/$(CONFIG)/Metrics

.PHONY: all build icon bundle run snapshot clean

all: bundle

build:
	swift build -c $(CONFIG)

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

clean:
	rm -rf .build build
