import AppKit
import SwiftUI

/// The monitor window draws no title of its own, so the SwiftUI header takes
/// the title bar's place. `isMovableByWindowBackground` already lets the header
/// drag the window, but the title bar's double-click action (fill/zoom or
/// minimize, per System Settings) is lost. This window restores it for the
/// transparent title bar and the header band beneath it.
final class MetricsWindow: NSWindow {
    /// Height of the content area that reads as window chrome. Covers the
    /// empty title bar and the "Metrics" header in every layout.
    private let headerBand: CGFloat = 72

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown,
           event.clickCount == 2,
           !styleMask.contains(.fullScreen),
           isInTopBand(event.locationInWindow) {
            performTitleBarDoubleClick()
            return
        }
        super.sendEvent(event)
    }

    private func isInTopBand(_ location: NSPoint) -> Bool {
        let contentTop = contentLayoutRect.maxY
        return location.y >= contentTop - headerBand && location.y <= frame.height
    }

    private func performTitleBarDoubleClick() {
        switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
        case "Minimize":
            miniaturize(nil)
        case "None":
            break
        default:
            zoom(nil)
        }
    }
}

@MainActor
final class WindowManager: NSObject, NSWindowDelegate {
    static let shared = WindowManager()

    private var window: NSWindow?
    private var store: MetricsStore?

    func configure(store: MetricsStore) {
        self.store = store
    }

    func show() {
        guard let store else { return }

        if window == nil {
            let hosting = NSHostingView(rootView: MonitorView(store: store))
            let newWindow = MetricsWindow(
                contentRect: NSRect(x: 0, y: 0, width: 780, height: 610),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            newWindow.title = "Metrics"
            newWindow.titlebarAppearsTransparent = true
            newWindow.titleVisibility = .hidden
            newWindow.titlebarSeparatorStyle = .none
            newWindow.isMovableByWindowBackground = true
            newWindow.backgroundColor = Tokens.backgroundNSColor
            newWindow.contentView = hosting
            newWindow.minSize = NSSize(width: 440, height: 330)
            newWindow.collectionBehavior.insert(.fullScreenPrimary)
            newWindow.isReleasedWhenClosed = false
            newWindow.delegate = self
            newWindow.center()
            window = newWindow
        }

        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}
