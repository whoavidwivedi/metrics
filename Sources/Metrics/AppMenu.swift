import AppKit

@MainActor
final class AppMenu: NSObject {
    static let shared = AppMenu()

    func show() {
        let menu = NSMenu()

        let launch = NSMenuItem(
            title: "Launch at Login",
            action: #selector(toggleLaunch),
            keyEquivalent: ""
        )
        launch.target = self
        launch.state = LaunchAtLogin.isEnabled ? .on : .off
        menu.addItem(launch)

        menu.addItem(.separator())

        let about = NSMenuItem(title: "About Metrics", action: #selector(showAbout), keyEquivalent: "")
        about.target = self
        menu.addItem(about)

        let activity = NSMenuItem(
            title: "Activity Monitor",
            action: #selector(openActivityMonitor),
            keyEquivalent: ""
        )
        activity.target = self
        menu.addItem(activity)

        menu.addItem(.separator())

        let updates = UpdateManager.shared
        if let available = updates.availableUpdate {
            let update = NSMenuItem(
                title: "Update to \(available.version)…",
                action: #selector(installUpdate),
                keyEquivalent: ""
            )
            update.target = self
            update.image = NSImage(
                systemSymbolName: "arrow.down.circle",
                accessibilityDescription: nil
            )
            menu.addItem(update)
        } else {
            let check = NSMenuItem(
                title: "Check for Updates…",
                action: #selector(checkForUpdates),
                keyEquivalent: ""
            )
            check.target = self
            check.isEnabled = !updates.isBusy
            menu.addItem(check)
        }

        let automatic = NSMenuItem(
            title: "Automatically Check for Updates",
            action: #selector(toggleAutomaticChecks),
            keyEquivalent: ""
        )
        automatic.target = self
        automatic.state = updates.automaticallyChecksForUpdates ? .on : .off
        menu.addItem(automatic)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit Metrics", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @objc private func toggleLaunch(_ item: NSMenuItem) {
        LaunchAtLogin.set(!LaunchAtLogin.isEnabled)
        item.state = LaunchAtLogin.isEnabled ? .on : .off
    }

    @objc private func showAbout(_ item: NSMenuItem) {
        NSApp.orderFrontStandardAboutPanel(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func openActivityMonitor(_ item: NSMenuItem) {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
    }

    @objc private func checkForUpdates(_ item: NSMenuItem) {
        UpdateManager.shared.checkForUpdates(manual: true)
    }

    @objc private func installUpdate(_ item: NSMenuItem) {
        UpdateManager.shared.installAvailableUpdate()
    }

    @objc private func toggleAutomaticChecks(_ item: NSMenuItem) {
        let enabled = !UpdateManager.shared.automaticallyChecksForUpdates
        UpdateManager.shared.setAutomaticallyChecksForUpdates(enabled)
        item.state = enabled ? .on : .off
    }

    @objc private func quit(_ item: NSMenuItem) {
        NSApp.terminate(nil)
    }
}
