<p align="center">
  <img src="assets/icon.png" width="112" alt="Metrics app icon" />
</p>

<h1 align="center">Metrics</h1>

<p align="center">
  <strong>A quiet, native macOS system monitor for the menu bar.</strong><br />
  CPU, memory, disk and temperature — sampled directly from the kernel and SMC.
</p>

<p align="center">
  <a href="https://github.com/whoavidwivedi/metrics/releases/latest"><img src="https://img.shields.io/github/v/release/whoavidwivedi/metrics?style=flat-square&color=black&label=Release" alt="Latest release"></a>
  <a href="https://github.com/whoavidwivedi/metrics/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/whoavidwivedi/metrics/ci.yml?branch=main&style=flat-square&color=black&label=CI" alt="CI status"></a>
  <img src="https://img.shields.io/badge/Platform-macOS%2014%2B-black?style=flat-square&logo=apple" alt="Platform: macOS 14+">
  <img src="https://img.shields.io/badge/Universal-arm64%20%7C%20x86__64-black?style=flat-square&logo=apple" alt="Universal binary">
  <img src="https://img.shields.io/badge/Swift-6-black?style=flat-square&logo=swift" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/whoavidwivedi/metrics?style=flat-square&color=black" alt="License: MIT"></a>
  <a href="https://github.com/whoavidwivedi/metrics/pulls"><img src="https://img.shields.io/badge/PRs-Welcome-black?style=flat-square" alt="PRs welcome"></a>
</p>

<p align="center">
  <img src="docs/monitor.png" width="820" alt="Metrics monitor window showing CPU, memory, disk and temperature charts" />
</p>

Metrics is one Swift process that lives in the menu bar and nothing else. It has
no Dock icon, no helper daemons, no analytics and no permission prompts. Every
reading comes from public macOS interfaces: Mach host statistics, volume resource
values and the AppleSMC. Its only outbound traffic is the update check and, when
you press the update button, the release download from GitHub.

---

## Highlights

- **Live menu bar readout** — a 30-second CPU sparkline plus the current
  percentage, updated every second. The sparkline is a template image, so it
  follows the menu bar in light, dark and tinted appearances.
- **Popover dashboard** — clicking the status item opens a compact dashboard with
  scrolling 60-second charts for CPU, memory, disk and temperature.
- **Monitor window** — a larger, resizable window with the same history,
  stacked series breakdowns and legends.
- **Responsive by size** — the monitor rearranges itself from tall graphs in full
  screen to a four-column numbers strip, a stacked list, or a 440 × 330 corner
  widget, without clipping or scrolling.
- **Real system data** — `host_statistics`, `host_statistics64`, volume resource
  values, and SMC temperature sensors read directly through IOKit.
- **Apple Silicon aware** — reads the `Tp**` SMC keys used for CPU core
  temperatures on M-series Macs, with Intel fallbacks and a graceful
  “unavailable” state.
- **Native artwork** — the metric glyphs are drawn by macOS from the same
  symbol-and-enclosure recipes System Settings uses. They stay sharp at every
  scale and match the OS in both appearances.
- **Menu bar only** — no Dock icon and no background services. Launch at Login is
  opt-in through `SMAppService`.
- **In-place updates** — Metrics checks GitHub Releases in the background. When a
  newer build exists, the popover and monitor window show an “Update available”
  row with an update button. The download is checked against `SHA256SUMS.txt`,
  verified as a signed Metrics bundle, then swapped in and relaunched.

## Install

### Installer

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/whoavidwivedi/metrics/main/scripts/install.sh)"
```

The installer:

1. resolves the latest published release from GitHub,
2. downloads the ZIP and `SHA256SUMS.txt` and verifies the archive checksum,
3. extracts the app and verifies its bundle identifier, version and code
   signature,
4. installs to `/Applications` (or `~/Applications` when needed) without `sudo`,
5. clears the `com.apple.quarantine` attribute from the installed bundle so the
   ad-hoc signed app opens without a Gatekeeper prompt, and
6. launches Metrics.

Quarantine removal is scoped to this app bundle. It does not disable Gatekeeper
system-wide. The installer is short and readable:
[`scripts/install.sh`](scripts/install.sh).

| Option | Effect |
| :--- | :--- |
| `--dry-run` | Download and verify without installing |
| `--reinstall` | Replace an installed copy even when it is current |
| `--quit-running` | Quit Metrics without prompting before replacing it |
| `--no-open` | Install without launching afterwards |
| `--applications-dir=PATH` | Install into a specific Applications folder |
| `--help` | Show usage |

### Manual install

Download `Metrics-v1.0.1-macOS.zip` from
[Releases](https://github.com/whoavidwivedi/metrics/releases/latest), unzip it, and
move `Metrics.app` to `/Applications`. If macOS blocks the first launch, clear the
download flag yourself:

```bash
xattr -dr com.apple.quarantine /Applications/Metrics.app
open /Applications/Metrics.app
```

### Requirements

- macOS 14 Sonoma or later
- Apple Silicon or Intel — the published app is a universal binary
- No kernel extensions, accessibility access or other permissions

## Usage

Click the menu bar item to open the dashboard.

- **Monitor** opens the resizable monitor window.
- **Gear** opens Launch at Login, About Metrics, Activity Monitor, update checks
  and Quit.
- **Quit** exits the app.

When a newer release exists, a quiet “Update available” row appears in both the
popover and the monitor window. **Update** downloads the release, verifies its
checksum and signature, replaces the installed app, and reopens Metrics.

The monitor window can be resized from a full-screen dashboard down to a small
corner widget. Double-clicking its title bar or header applies the macOS
Fill/Zoom or Minimize setting from **System Settings → Desktop & Dock**.

## Updates

Metrics checks the project’s latest GitHub release shortly after launch and then
every six hours. Automatic checks can be turned off from the gear menu; **Check
for Updates…** still works on demand.

An update is only downloaded after you press the update button. The updater:

1. reads the latest published release from the GitHub API,
2. downloads `Metrics-v<version>-macOS.zip` and `SHA256SUMS.txt`,
3. verifies the archive’s SHA-256 digest,
4. extracts the app and verifies its bundle identifier, version and code
   signature,
5. hands the replacement to a small detached shell helper that waits for Metrics
   to quit, swaps the bundle, clears the download quarantine flag and relaunches
   the new version. If relaunch fails, the previous app is restored.

The helper and the update code ship in this repository:
[`UpdateManager.swift`](Sources/Metrics/UpdateManager.swift).

## What it measures

| Metric | Source | Details |
| :--- | :--- | :--- |
| **CPU** | `host_statistics` → `HOST_CPU_LOAD_INFO` | One-second deltas of user, system, idle and nice ticks. User and system are kept as separate series. |
| **Memory** | `host_statistics64` → `HOST_VM_INFO64` | App + wired + compressed, with cached files reported separately. Binary gigabytes, always one decimal place. |
| **Disk** | Boot volume resource values | Used and available bytes for `/`. Decimal gigabytes, formatted like Finder. |
| **Temperature** | AppleSMC | Probes the Apple Silicon `Tp**` core keys and Intel fallbacks, plus a battery sensor when present. Disk and CPU temperatures refresh every three seconds. |

Memory follows Activity Monitor’s accounting. Disk capacity follows Finder’s
decimal units. A missing SMC key shows a dash rather than a fabricated value.

## Design

The interface follows shadcn’s neutral `base-mira` preset: white or near-black
surfaces, hairline borders, system typography, and a narrow cool accent range
reserved for the data itself.

- CPU uses azure, memory moves through indigo, sky and lilac, disk uses deep teal,
  and temperature crosses green, orange and red at 62 °C and 82 °C.
- Values use tabular figures and animate with numeric transitions; charts scroll
  continuously at the one-second sample cadence.
- No accent color is applied to titles, controls or surfaces.

### Responsive layouts

The monitor window reads its own content size and chooses one of four
arrangements. Values never shrink into illegibility, and charts appear only when
there is room for them to mean something.

| Window size | Arrangement |
| :--- | :--- |
| ≥ 1080 × 800 | Full screen: tall graphs, 56 pt values, spacious padding |
| ≥ 580 × 520 | Standard 2×2 graph dashboard |
| ≥ 1040 wide, < 520 tall | Compact strip: four number-only columns |
| ≥ 640 tall, < 580 wide | Compact list: four stacked number-only cards |
| Anything else | Compact 2×2 number-only grid, down to 440 × 330 |

| Full screen | Half screen |
| :---: | :---: |
| ![Full screen layout](docs/layout-full.png) | ![Half screen layout](docs/layout-half.png) |

| Quarter screen | Tall, narrow window |
| :---: | :---: |
| ![Quarter screen layout](docs/layout-quarter.png) | ![Tall narrow layout](docs/layout-narrow.png) |

## Build from source

Requirements: macOS 14 or later, the Xcode command line tools, and Swift 6.

```bash
git clone https://github.com/whoavidwivedi/metrics.git
cd metrics

make bundle          # universal release build + app icon + bundle
open build/Metrics.app
```

`make bundle` produces `build/Metrics.app` and signs it ad-hoc. To build for one
architecture only:

```bash
make bundle ARCHS=arm64
```

The underlying build script can also be run directly:

```bash
scripts/build-universal.sh release
.build/universal/Metrics --monitor
```

### Packaging

```bash
make package
```

This writes `dist/Metrics-v<version>-macOS.zip`, `dist/SHA256SUMS.txt` and
`dist/Metrics-install.command`. The same script is used by CI.

### Snapshots

The app can render its UI offscreen without a screen-recording permission:

```bash
./build/Metrics.app/Contents/MacOS/Metrics --snapshot build/monitor.png --size 1470x930
./build/Metrics.app/Contents/MacOS/Metrics --snapshot build/popover.png --popover
./build/Metrics.app/Contents/MacOS/Metrics --snapshot build/compact.png --size 440x330 --dark
./build/Metrics.app/Contents/MacOS/Metrics --snapshot-menubar build/menubar.png --demo
```

Use `--size WIDTHxHEIGHT` for any breakpoint, `--dark` for the dark appearance,
and `--popover` for the menu bar dashboard.

## Repository layout

| Path | Purpose |
| :--- | :--- |
| `Sources/Metrics/MetricsStore.swift` | Sampling, history buffers, formatting, menu bar graph |
| `Sources/Metrics/SMC.swift` | Read-only AppleSMC temperature reader |
| `Sources/Metrics/Theme.swift` | shadcn-neutral design tokens, light and dark |
| `Sources/Metrics/Components.swift` | History charts, cards, icons and shared controls |
| `Sources/Metrics/SystemIcon.swift` | Metric glyphs rendered from exported macOS icon types |
| `Sources/Metrics/DashboardView.swift` | Menu bar popover |
| `Sources/Metrics/MonitorView.swift` | Responsive monitor window |
| `Sources/Metrics/WindowManager.swift` | Window lifecycle, activation policy and chrome |
| `Sources/Metrics/UpdateManager.swift` | GitHub release checks, verified download and in-place update |
| `Sources/Metrics/AppMenu.swift` | Native gear menu |
| `Packaging/AppIcon.icon` | Icon Composer document with layered, adaptive artwork |
| `Tools/GenerateIcon.swift` | Draws the icon layers and the `.icns` fallback |
| `scripts/build-icon.sh` | Compiles the icon with `actool` and `iconutil` |
| `scripts/build-app.sh` | Assembles and signs the app bundle |
| `scripts/package-release.sh` | Builds the release ZIP and checksum manifest |
| `scripts/install.sh` | Verified download, install and quarantine handling |

## Privacy

Metrics collects no analytics and stores no personal data. Everything it reads
stays on the Mac. While automatic checks are on, the app sends an unauthenticated
`GET` to the GitHub Releases API shortly after launch and every six hours to
compare versions. Pressing the update button downloads the release ZIP and its
checksum from GitHub. No metrics readings, device identifiers or usage data are
sent.

The installer also contacts GitHub Releases to download and verify the app. All
of these requests go only to GitHub; there are no third-party services, accounts
or tracking endpoints.

## Contributing

Contributions, feedback and pull requests are welcome.

- Read [CONTRIBUTING.md](CONTRIBUTING.md) for engineering principles, build
  commands and the pull request process.
- Review the [Code of Conduct](CODE_OF_CONDUCT.md).
- Report security issues privately through [SECURITY.md](SECURITY.md).

## License

Metrics is open source under the [MIT License](LICENSE).
