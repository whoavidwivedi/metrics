# Changelog

All notable changes to Metrics are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[semantic versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.0.1] — 2026-12-02

### Added

- Automatic update checks against GitHub Releases, with an “Update available” row
  in the popover and monitor window and a one-click **Update** button.
- In-app updater that verifies the release checksum, bundle version and code
  signature, replaces the installed app through a detached helper and relaunches
  Metrics. The previous app is restored if relaunch fails.
- **Check for Updates…** and **Automatically Check for Updates** in the gear menu.

### Changed

- Replaced the app icon with a layered Icon Composer document: a silver tile,
  graphite instrument face, graded blue metric ring and white indicator, with
  automatic dark and tinted renditions plus a full `.icns` fallback.

## [1.0.0] — 2026-12-01

### Added

- Menu bar status item with a 30-second CPU sparkline and a live percentage,
  drawn as a template image so it adapts to light, dark and tinted menu bars.
- Popover dashboard with scrolling 60-second charts for CPU, memory, disk and
  temperature.
- Resizable monitor window with tall graphs, a standard 2×2 dashboard, a
  four-column strip, a stacked list, and a numbers-only compact grid.
- Direct sampling from Mach host statistics, volume resource values and the
  AppleSMC, including Apple Silicon `Tp**` temperature keys and Intel fallbacks.
- Native metric artwork rendered by macOS from exported graphic-icon recipes.
- Launch at Login through `SMAppService`, a native gear menu, and Activity
  Monitor hand-off.
- Menu bar double-click support for the system Fill/Zoom or Minimize action.
- Offscreen snapshot commands for the dashboard, monitor layouts and status item.

### Changed

- Memory uses binary gigabytes and always keeps one decimal place.
- Disk capacity uses Finder-style decimal units.
- Surfaces and typography follow shadcn's neutral `base-mira` preset, with
  color reserved for data.

[1.0.1]: https://github.com/whoavidwivedi/metrics/releases/tag/v1.0.1
[1.0.0]: https://github.com/whoavidwivedi/metrics/releases/tag/v1.0.0
