# Security Policy

## Supported versions

Metrics receives fixes for the latest minor release:

| Version | Supported |
| :--- | :--- |
| 1.0.x | :white_check_mark: |
| < 1.0.0 | :x: |

## Security posture

Metrics is designed to be auditable and quiet:

- **One update endpoint.** The app has no analytics or telemetry. Its automatic
  outbound request is an unauthenticated read of the GitHub Releases API, used to
  discover a newer version. The release download happens only after the user
  presses the update button. Automatic checks can be disabled from the gear menu.
- **No special permissions.** It reads CPU, memory, disk and temperature data
  through public Mach, Foundation and IOKit interfaces. It does not install
  kernel extensions, run helpers or request accessibility access.
- **Read-only hardware access.** The AppleSMC reader is limited to sensor keys
  and never writes to the SMC.
- **Single process.** No login helper or background daemon. Launch at Login uses
  `SMAppService` and can be removed from System Settings.
- **Verified distribution.** Release archives are published with a SHA-256
  checksum. Both the installer and the in-app updater verify the archive
  checksum, bundle identifier, version and code signature before replacing an
  installed copy. A failed update restores the previous app.

### Code signing

Metrics 1.0.1 is ad-hoc signed rather than notarized with an Apple Developer ID.
The installer and in-app updater remove the `com.apple.quarantine` attribute from
the installed copy so macOS can open it. This is a local, per-app action: it never
disables Gatekeeper system-wide, never uses `sudo`, and never asks for elevated
permissions. Both paths can be inspected in
[`scripts/install.sh`](scripts/install.sh) and
[`UpdateManager.swift`](Sources/Metrics/UpdateManager.swift) before they run.

## Reporting a vulnerability

Please do not open a public issue for a security defect.

1. Use GitHub's [private vulnerability reporting](https://github.com/whoavidwivedi/metrics/security/advisories/new).
2. Or email `theavidwivedi@gmail.com` with the subject
   `[SECURITY] Metrics Vulnerability Report`.

Include the macOS version, Mac model, Metrics version, a description of the
impact, and a minimal reproduction if possible. Reports are acknowledged within
48 hours, and a coordinated fix and advisory will follow.
