# Contributing to Metrics

Thanks for helping improve Metrics. It is a deliberately small app: one native
process, four metrics, one update endpoint and no third-party dependencies.
Please keep changes in that spirit.

Read the [Code of Conduct](CODE_OF_CONDUCT.md) and [Security Policy](SECURITY.md)
before contributing.

---

## Engineering principles

1. **Native only.** SwiftUI and AppKit, with no WebView, Electron, JavaScript or
   third-party packages. The only frameworks are the ones shipped with macOS.
2. **Four metrics, measured properly.** CPU, memory, disk and temperature. New
   data sources are welcome when they make one of those four more accurate or
   more useful; new dashboard categories are out of scope.
3. **Calm by default.** Surfaces and typography come from the `base-mira`
   neutral tokens in `Theme.swift`. Accent colors belong to data, never to
   titles, surfaces or chrome. Avoid ad-hoc gradients and shadows.
4. **No surprises.** No analytics, no telemetry, no permissions and no network
   requests beyond the explicit GitHub update path. Automatic checks stay
   optional and the app never downloads an update without the user pressing the
   button.
5. **Zero warnings.** Builds must be clean under the project's Swift settings.

---

## Local development

Requirements: macOS 14 or later, the Xcode command line tools, and Swift 6.

```bash
git clone https://github.com/whoavidwivedi/metrics.git
cd metrics

make bundle          # universal release build + app icon + bundle
open build/Metrics.app
```

Useful targets:

| Command | Purpose |
| --- | --- |
| `make build` | Compile only |
| `make bundle` | Assemble `build/Metrics.app` |
| `make run` | Build and launch |
| `make snapshot` | Render dashboard and popover snapshots |
| `make package` | Produce the release ZIP and checksums in `dist/` |
| `make clean` | Remove build products |

The app reads live hardware counters, so most verification is manual. Use the
offscreen snapshot commands to compare layouts at each breakpoint:

```bash
./build/Metrics.app/Contents/MacOS/Metrics --snapshot build/monitor.png --size 1470x930
./build/Metrics.app/Contents/MacOS/Metrics --snapshot build/compact.png --size 440x330
./build/Metrics.app/Contents/MacOS/Metrics --snapshot-menubar build/menubar.png --demo
```

---

## Branch and commit conventions

Use conventional commit prefixes and short, descriptive branches:

- `feat/...` for new behavior
- `fix/...` for correctness fixes
- `perf/...` for sampling or rendering work
- `docs/...` for documentation
- `ci/...` for workflows and release tooling
- `refactor/...` for internal changes with no behavior change

Keep commits focused. Include a short explanation of the user-visible change in
the commit body when the title alone is not enough.

---

## Pull requests

1. Branch from `main`.
2. Make the smallest change that solves the problem.
3. Run `make bundle`, then check light and dark appearances at full size,
   half size, quarter size, a tall narrow window and the 440×330 minimum.
4. Confirm the menu bar item still reads correctly in both appearances.
5. Open a pull request using the template. Describe the metric semantics you
   touched if the change affects measurement or formatting.

By contributing, you agree that your work is licensed under the project's
[MIT License](LICENSE).
