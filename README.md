# Metrics

A native macOS menu bar monitor for CPU, memory, disk and temperature. Built with SwiftUI and AppKit, no third-party dependencies, no network access, no permissions required. The surfaces and typography come from shadcn's neutral `base-mira` preset — white cards, hairline borders, system type — with a narrow, cool accent range reserved for the data: azure CPU, indigo → sky → lilac memory, deep teal disk, and a green → orange → red temperature scale.

![Metrics monitor window](docs/monitor.png)

## Features

- **Live menu bar readout** — a 30-second CPU sparkline plus the current percentage, updated every second. Click for the full CPU, memory, disk and temperature dashboard.
- **Click for a dashboard** — a compact popover with a scrolling 60-second graph for CPU, memory, disk and temperature.
- **Monitor window** — a larger, resizable window with the same graphs, stacked series breakdowns and legends.
- **Responsive by size** — the monitor rearranges itself from tall graphs in full screen to a four-column numbers strip in a short, wide window, and down to a 440×330 corner widget, without clipping or scrolling.
- **Real system data** — `host_statistics`, `host_statistics64`, `statfs`/volume resource values, and SMC temperature sensors read directly from IOKit.
- **Apple Silicon aware** — reads the `Tp**` SMC keys used for CPU core temperatures on M-series Macs, with Intel fallbacks and a graceful "unavailable" state.
- **System icons** — the CPU, memory, disk and temperature glyphs are drawn by macOS itself, using the same symbol-and-enclosure recipes System Settings declares, so they stay sharp at every scale and match the OS in both appearances.
- **Menu bar only** — no Dock icon, no background daemons, no login item unless you enable one.

## Screenshots

| Light | Dark |
| --- | --- |
| ![Monitor, light](docs/monitor.png) | ![Monitor, dark](docs/monitor-dark.png) |
| ![Popover, light](docs/popover.png) | ![Popover, dark](docs/popover-dark.png) |

### Menu bar item

The status item is a template sparkline with the current CPU percentage, sized to sit quietly beside the system items.

| Light | Dark |
| --- | --- |
| ![Menu bar, light](docs/menubar.png) | ![Menu bar, dark](docs/menubar-dark.png) |

## Responsive layouts

The monitor window reads its own content size and chooses one of four arrangements. The numbers never shrink into illegibility and the charts only appear when there is room for them to mean something.

| Full screen or large window | Half screen |
| --- | --- |
| ![Full screen layout](docs/layout-full.png) | ![Half screen layout](docs/layout-half.png) |
| Tall graphs, large values, built for a display. | The same 2×2 graph cards, stretched to portrait proportions. |

| Quarter screen | Tall, narrow window |
| --- | --- |
| ![Quarter screen layout](docs/layout-quarter.png) | ![Tall narrow layout](docs/layout-narrow.png) |
| Charts give way to numbers when the window is short. | A single stacked list keeps the reading order when width is scarce. |

A short, wide window — the bottom half of a display — becomes a four-column strip:

![Short wide layout](docs/layout-widehalf.png)

| Window size | Arrangement |
| --- | --- |
| ≥ 1080 × 800 | Full screen: tall graphs, 56 pt values, spacious padding |
| ≥ 580 × 520 | Windowed: the standard 2×2 graph dashboard |
| ≥ 1040 wide, < 520 tall | Compact strip: four number-only columns |
| ≥ 640 tall, < 580 wide | Compact list: four stacked number-only cards |
| Anything else | Compact 2×2 number-only grid, down to the 440 × 330 minimum |

## Build and run

Requires macOS 14+ and the Xcode command line tools (Swift 6).

```bash
make bundle   # compile, generate the app icon, assemble build/Metrics.app
make run      # launch it
```

Or build with SwiftPM directly:

```bash
swift build -c release
.build/release/Metrics --monitor
```

To keep it around, copy the bundle into `/Applications`:

```bash
cp -R build/Metrics.app /Applications/
open /Applications/Metrics.app
```

## Usage

Click the menu bar histogram to open the popover.

- **Monitor** opens the full window.
- **Gear** offers Launch at Login, About, and Activity Monitor.
- **Quit** exits.

The app samples once a second. CPU and memory counters come from Mach; disk free space comes from the boot volume; temperature comes from the SMC. Nothing is sent off the machine.

## Development

```bash
make snapshot   # render build/snapshot.png and build/popover.png offscreen
```

`Metrics --monitor` opens the monitor window on launch, and `Metrics --snapshot <path> [--popover] [--dark] [--size 1470x930]` renders the UI to a PNG without a screen recording permission prompt. `--size` renders the responsive layouts at any window size. `Metrics --snapshot-menubar <path> [--dark] [--demo]` renders the status item against a simulated menu bar.

### Layout

| File | Purpose |
| --- | --- |
| `Sources/Metrics/MetricsStore.swift` | Sampling, history buffers, formatting, menu bar graph |
| `Sources/Metrics/SMC.swift` | Raw AppleSMC reader for CPU and battery temperatures |
| `Sources/Metrics/Theme.swift` | shadcn-neutral design tokens, light and dark |
| `Sources/Metrics/Components.swift` | Shared visual components (scrolling history charts, cards, icons) |
| `Sources/Metrics/SystemIcon.swift` | Metric glyphs rendered from the bundle's declared macOS graphic-icon types |
| `Sources/Metrics/DashboardView.swift` | Menu bar popover |
| `Sources/Metrics/MonitorView.swift` | Detached monitor window |
| `Sources/Metrics/WindowManager.swift` | Window lifecycle and activation policy |
| `Sources/Metrics/AppMenu.swift` | Native gear menu |
| `Tools/GenerateIcon.swift` | Draws the app icon and iconset |

## Notes

- Temperature keys vary between Mac models. Metrics probes a list of known SMC keys and shows a dash if none respond.
- Memory follows Activity Monitor's accounting: app + wired + compressed, with file cache reported separately.
- Disk figures are decimal (Finder style); memory figures are binary (Activity Monitor style).
