import AppKit
import Combine
import CryptoKit
import Foundation

struct AvailableUpdate: Equatable {
    let version: String
    let tag: String
    let releaseNotes: String
    let pageURL: URL

    var archiveName: String { "Metrics-v\(version)-macOS.zip" }
}

/// Checks the project's GitHub Releases feed and installs a newer build on
/// request. The monitoring path stays entirely local; this is the only code in
/// the app that makes an outbound request.
@MainActor
final class UpdateManager: ObservableObject {
    static let shared = UpdateManager()

    enum Activity: Equatable {
        case idle
        case checking
        case downloading
        case installing
    }

    @Published private(set) var availableUpdate: AvailableUpdate?
    @Published private(set) var activity: Activity = .idle
    @Published private(set) var failure: String?
    @Published private(set) var lastCheckedAt: Date?
    @Published private(set) var automaticallyChecksForUpdates: Bool

    var hasUpdate: Bool { availableUpdate != nil }
    var isBusy: Bool { activity != .idle }

    var installedVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    private let repository = "whoavidwivedi/metrics"
    private let bundleIdentifier = "com.whoavidwivedi.metrics"
    private let automaticChecksKey = "MetricsAutomaticUpdateChecks"
    private let checkInterval: TimeInterval = 6 * 60 * 60

    private var timer: Timer?
    private var started = false
    private var checkTask: Task<Void, Never>?
    private var installTask: Task<Void, Never>?

    private init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "MetricsAutomaticUpdateChecks") == nil {
            automaticallyChecksForUpdates = true
        } else {
            automaticallyChecksForUpdates = defaults.bool(forKey: "MetricsAutomaticUpdateChecks")
        }
    }

    func start() {
        guard !started else { return }
        started = true
        guard automaticallyChecksForUpdates else { return }

        scheduleTimer()

        // Let the menu bar and dashboard settle before touching the network.
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard let self, self.automaticallyChecksForUpdates else { return }
            self.checkForUpdates()
        }
    }

    func setAutomaticallyChecksForUpdates(_ enabled: Bool) {
        guard enabled != automaticallyChecksForUpdates else { return }
        automaticallyChecksForUpdates = enabled
        UserDefaults.standard.set(enabled, forKey: automaticChecksKey)

        if enabled {
            if started {
                scheduleTimer()
                checkForUpdates()
            }
        } else {
            timer?.invalidate()
            timer = nil
        }
    }

    func checkForUpdates(manual: Bool = false) {
        guard checkTask == nil, installTask == nil else { return }

        checkTask = Task { @MainActor [weak self] in
            guard let self else { return }
            self.activity = .checking

            defer {
                self.checkTask = nil
                if self.activity == .checking {
                    self.activity = .idle
                }
            }

            do {
                let update = try await self.fetchLatestRelease()
                self.lastCheckedAt = Date()

                // An install may have started while the request was in flight.
                guard self.installTask == nil else { return }

                guard let installed = SemanticVersion(self.installedVersion),
                      let latest = SemanticVersion(update.version) else {
                    throw UpdateError.invalidVersion(update.version)
                }

                if latest > installed {
                    self.availableUpdate = update
                    self.failure = nil
                } else {
                    self.availableUpdate = nil
                    if manual {
                        self.presentUpToDateAlert()
                    }
                }
            } catch {
                if manual {
                    self.presentCheckFailedAlert(error)
                }
            }
        }
    }

    func installAvailableUpdate() {
        guard let update = availableUpdate, installTask == nil else { return }

        failure = nil
        activity = .downloading

        installTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.installTask = nil }

            do {
                let staged = try await self.prepare(update)
                self.activity = .installing
                try self.launchInstaller(staged)

                // Give the banner a moment to show "Restarting Metrics…".
                try? await Task.sleep(nanoseconds: 700_000_000)
                NSApp.terminate(nil)
            } catch {
                self.failure = error.localizedDescription
                self.activity = .idle
            }
        }
    }

    // MARK: - Release feed

    private struct ReleasePayload: Decodable {
        struct Asset: Decodable {
            let name: String
        }

        let tagName: String
        let htmlURL: String
        let body: String?
        let draft: Bool
        let prerelease: Bool
        let assets: [Asset]

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
            case body
            case draft
            case prerelease
            case assets
        }
    }

    private func fetchLatestRelease() async throws -> AvailableUpdate {
        var request = URLRequest(
            url: URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
        )
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Metrics/\(installedVersion) (macOS)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw UpdateError.invalidResponse
        }
        guard http.statusCode == 200 else {
            throw UpdateError.httpStatus(http.statusCode)
        }

        let payload = try JSONDecoder().decode(ReleasePayload.self, from: data)
        guard !payload.draft, !payload.prerelease else {
            throw UpdateError.noPublishedRelease
        }
        guard let version = SemanticVersion.normalized(payload.tagName) else {
            throw UpdateError.invalidVersion(payload.tagName)
        }

        let archive = "Metrics-v\(version)-macOS.zip"
        guard payload.assets.contains(where: { $0.name == archive }) else {
            throw UpdateError.missingAsset(archive)
        }

        return AvailableUpdate(
            version: version,
            tag: payload.tagName,
            releaseNotes: payload.body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            pageURL: URL(string: payload.htmlURL) ?? releasesPageURL
        )
    }

    private var releasesPageURL: URL {
        URL(string: "https://github.com/\(repository)/releases")!
    }

    private func assetURL(tag: String, name: String) -> URL {
        let encodedTag = tag.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? tag
        let encodedName = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? name
        return URL(string: "https://github.com/\(repository)/releases/download/\(encodedTag)/\(encodedName)")!
    }

    // MARK: - Download and verify

    private struct StagedUpdate {
        let appURL: URL
        let scratch: URL
    }

    private func prepare(_ update: AvailableUpdate) async throws -> StagedUpdate {
        let fileManager = FileManager.default
        let scratch = fileManager.temporaryDirectory
            .appendingPathComponent("Metrics-Update-\(UUID().uuidString)", isDirectory: true)

        try fileManager.createDirectory(at: scratch, withIntermediateDirectories: true)

        do {
            let archiveURL = scratch.appendingPathComponent(update.archiveName)
            let sumsURL = scratch.appendingPathComponent("SHA256SUMS.txt")

            try await download(assetURL(tag: update.tag, name: update.archiveName), to: archiveURL)
            try await download(assetURL(tag: update.tag, name: "SHA256SUMS.txt"), to: sumsURL)
            try verifyChecksum(archive: archiveURL, sums: sumsURL, name: update.archiveName)

            let extracted = scratch.appendingPathComponent("extracted", isDirectory: true)
            try run("/usr/bin/ditto", ["-xk", archiveURL.path, extracted.path])

            let app = extracted.appendingPathComponent("Metrics.app", isDirectory: true)
            try validate(app: app, update: update)

            return StagedUpdate(appURL: app, scratch: scratch)
        } catch {
            try? fileManager.removeItem(at: scratch)
            throw error
        }
    }

    private func download(_ url: URL, to destination: URL) async throws {
        var request = URLRequest(url: url)
        request.setValue("Metrics/\(installedVersion) (macOS)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 60

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw UpdateError.invalidResponse
        }
        guard http.statusCode == 200 else {
            throw UpdateError.httpStatus(http.statusCode)
        }
        guard !data.isEmpty else {
            throw UpdateError.emptyDownload
        }

        try data.write(to: destination, options: .atomic)
    }

    private func verifyChecksum(archive: URL, sums: URL, name: String) throws {
        guard let manifest = try? String(contentsOf: sums, encoding: .utf8) else {
            throw UpdateError.checksumUnavailable
        }

        var expected: String?
        for line in manifest.split(whereSeparator: \.isNewline) {
            let fields = line
                .split(whereSeparator: { $0 == " " || $0 == "\t" })
                .map(String.init)
            guard fields.count >= 2 else { continue }

            var file = fields[1]
            if file.hasPrefix("*") {
                file.removeFirst()
            }
            if file == name {
                expected = fields[0].lowercased()
                break
            }
        }

        guard let expected,
              expected.count == 64,
              expected.allSatisfy(\.isHexDigit) else {
            throw UpdateError.checksumUnavailable
        }

        let digest = SHA256.hash(data: try Data(contentsOf: archive))
            .map { String(format: "%02x", $0) }
            .joined()
        guard digest == expected else {
            throw UpdateError.checksumMismatch
        }
    }

    private func validate(app: URL, update: AvailableUpdate) throws {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: app.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            throw UpdateError.invalidBundle
        }

        let plistURL = app.appendingPathComponent("Contents/Info.plist")
        guard let plist = NSDictionary(contentsOf: plistURL) as? [String: Any],
              plist["CFBundleIdentifier"] as? String == bundleIdentifier,
              plist["CFBundleShortVersionString"] as? String == update.version else {
            throw UpdateError.invalidBundle
        }

        let executable = plist["CFBundleExecutable"] as? String ?? ""
        let executableURL = app.appendingPathComponent("Contents/MacOS/\(executable)")
        guard FileManager.default.isExecutableFile(atPath: executableURL.path) else {
            throw UpdateError.invalidBundle
        }

        try run(
            "/usr/bin/codesign",
            ["--verify", "--deep", "--strict", "-R=identifier \"\(bundleIdentifier)\"", app.path]
        )
    }

    @discardableResult
    private func run(_ executable: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        try process.run()
        process.waitUntilExit()

        let output = String(
            data: pipe.fileHandleForReading.readDataToEndOfFile(),
            encoding: .utf8
        ) ?? ""

        guard process.terminationStatus == 0 else {
            throw UpdateError.commandFailed(executable, output)
        }
        return output
    }

    // MARK: - Replace and relaunch

    private func launchInstaller(_ staged: StagedUpdate) throws {
        let destination = Bundle.main.bundleURL
        guard destination.pathExtension == "app" else {
            throw UpdateError.notAnAppBundle
        }

        let parent = destination.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: parent.path) else {
            throw UpdateError.unwritableLocation(parent)
        }

        let backup = parent.appendingPathComponent(
            ".Metrics.previous-\(UUID().uuidString).app",
            isDirectory: true
        )
        let scriptURL = staged.scratch.appendingPathComponent("install-update.sh")
        let logURL = staged.scratch.appendingPathComponent("install-update.log")
        _ = FileManager.default.createFile(atPath: logURL.path, contents: nil)

        let script = #"""
        #!/bin/sh
        set -u

        pid="$1"
        destination="$2"
        replacement="$3"
        backup="$4"
        scratch="$5"
        log="$6"

        # The running app keeps its executable mapped while this script waits.
        while kill -0 "$pid" 2>/dev/null; do
            sleep 0.2
        done

        if [ -e "$destination" ]; then
            rm -rf "$backup"
            if ! mv "$destination" "$backup"; then
                /usr/bin/open "$destination" >>"$log" 2>&1 || true
                exit 1
            fi
        fi

        if /usr/bin/ditto "$replacement" "$destination" >>"$log" 2>&1; then
            /usr/bin/xattr -dr com.apple.quarantine "$destination" 2>/dev/null || true
            if /usr/bin/open "$destination" >>"$log" 2>&1; then
                rm -rf "$backup" "$scratch"
                exit 0
            fi
        fi

        # Put the previous version back if the replacement could not launch.
        rm -rf "$destination"
        if [ -e "$backup" ]; then
            mv "$backup" "$destination"
        fi
        /usr/bin/open "$destination" >>"$log" 2>&1 || true
        exit 1
        """#

        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: scriptURL.path
        )

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            scriptURL.path,
            "\(ProcessInfo.processInfo.processIdentifier)",
            destination.path,
            staged.appURL.path,
            backup.path,
            staged.scratch.path,
            logURL.path
        ]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    // MARK: - Alerts

    private func presentUpToDateAlert() {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = "Metrics is up to date"
        alert.informativeText = "You’re running Metrics \(installedVersion), the latest version."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func presentCheckFailedAlert(_ error: Error) {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = "Couldn’t check for updates"
        alert.informativeText = """
        \(error.localizedDescription)

        You can also download the latest release from GitHub.
        """
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Open Releases")
        alert.addButton(withTitle: "OK")

        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(releasesPageURL)
        }
    }

    // MARK: - Scheduling

    private func scheduleTimer() {
        timer?.invalidate()

        let timer = Timer(timeInterval: checkInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkForUpdates()
            }
        }
        timer.tolerance = 300
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}

// MARK: - Version comparison

struct SemanticVersion: Comparable, CustomStringConvertible {
    let components: [Int]

    init?(_ raw: String) {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("v") || text.hasPrefix("V") {
            text.removeFirst()
        }
        if let separator = text.firstIndex(where: { $0 == "-" || $0 == "+" }) {
            text = String(text[..<separator])
        }

        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard !parts.isEmpty else { return nil }

        var parsed: [Int] = []
        for part in parts {
            guard !part.isEmpty,
                  part.allSatisfy(\.isNumber),
                  let value = Int(part) else {
                return nil
            }
            parsed.append(value)
        }
        components = parsed
    }

    static func normalized(_ raw: String) -> String? {
        SemanticVersion(raw)?.description
    }

    var description: String {
        components.map(String.init).joined(separator: ".")
    }

    static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        let count = max(lhs.components.count, rhs.components.count)
        for index in 0..<count {
            let left = index < lhs.components.count ? lhs.components[index] : 0
            let right = index < rhs.components.count ? rhs.components[index] : 0
            if left != right {
                return left < right
            }
        }
        return false
    }
}

// MARK: - Errors

private enum UpdateError: LocalizedError {
    case invalidResponse
    case httpStatus(Int)
    case noPublishedRelease
    case invalidVersion(String)
    case missingAsset(String)
    case emptyDownload
    case checksumUnavailable
    case checksumMismatch
    case invalidBundle
    case notAnAppBundle
    case unwritableLocation(URL)
    case commandFailed(String, String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "GitHub returned an unexpected response."
        case .httpStatus(let status):
            return "GitHub returned HTTP \(status)."
        case .noPublishedRelease:
            return "There is no published release to install."
        case .invalidVersion(let version):
            return "The release tag “\(version)” is not a valid version."
        case .missingAsset(let name):
            return "The release is missing \(name)."
        case .emptyDownload:
            return "The downloaded update was empty."
        case .checksumUnavailable:
            return "The release checksum could not be read."
        case .checksumMismatch:
            return "The downloaded update failed checksum verification."
        case .invalidBundle:
            return "The downloaded app failed bundle verification."
        case .notAnAppBundle:
            return "Metrics is not running from an app bundle."
        case .unwritableLocation(let url):
            return "Metrics can’t update in \(url.path). Move it to a writable Applications folder and try again."
        case .commandFailed(let command, let output):
            let detail = output.trimmingCharacters(in: .whitespacesAndNewlines)
            return detail.isEmpty
                ? "\(command) failed while preparing the update."
                : "\(command) failed: \(detail)"
        }
    }
}
