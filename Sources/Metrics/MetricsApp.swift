import SwiftUI
import AppKit

struct MenuBarLabel: View {
    @ObservedObject var store: MetricsStore

    private var summary: String {
        let cpu = Format.percent(store.cpu.usage)
        let memory = Format.bytes(store.memory.used)
        let temperature = store.thermal.cpuCelsius
            .map { "\(Int($0.rounded()))°C" } ?? "temperature unavailable"
        return "CPU \(cpu)% · Memory \(memory) used · \(temperature)"
    }

    var body: some View {
        MenuBarReading(
            image: store.menuBarImage,
            value: "\(Format.percent(store.cpu.usage))%"
        )
        .help(summary)
        .accessibilityLabel("Metrics. \(summary)")
    }
}

private struct MenuBarReading: View {
    let image: NSImage
    let value: String

    var body: some View {
        HStack(spacing: 5) {
            Image(nsImage: image)
                .accessibilityHidden(true)
            Text(value)
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .lineLimit(1)
                .frame(minWidth: 25, alignment: .trailing)
        }
    }
}

/// A stand-in for the system menu bar, used only by `--snapshot-menubar` so the
/// status item can be inspected without screen-recording permission.
private struct MenuBarPreview: View {
    @ObservedObject var store: MetricsStore
    let dark: Bool
    let demo: Bool

    private static let demoValues: [Double] = [
        0.12, 0.10, 0.16, 0.24, 0.32, 0.28, 0.36, 0.52, 0.46, 0.34,
        0.30, 0.42, 0.58, 0.72, 0.64, 0.50, 0.44, 0.38, 0.46, 0.60,
        0.55, 0.40, 0.34, 0.28, 0.22, 0.26, 0.34, 0.36, 0.40, 0.42
    ]

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            if demo {
                MenuBarReading(
                    image: MenuBarGraph.image(values: Self.demoValues),
                    value: "42%"
                )
            } else {
                MenuBarLabel(store: store)
            }
            Spacer().frame(width: 18)
        }
        .frame(width: 300, height: 28)
        .foregroundStyle(dark ? Color.white : Color.black)
        .background(dark ? Color(white: 0.12) : Color(white: 0.97))
        .environment(\.colorScheme, dark ? .dark : .light)
    }
}

@main
struct MetricsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = MetricsStore.shared

    var body: some Scene {
        MenuBarExtra {
            DashboardView(store: store)
        } label: {
            MenuBarLabel(store: store)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        WindowManager.shared.configure(store: MetricsStore.shared)

        if let index = CommandLine.arguments.firstIndex(of: "--snapshot-menubar") {
            let path = CommandLine.arguments.count > index + 1
                ? CommandLine.arguments[index + 1]
                : "build/menubar.png"
            let dark = CommandLine.arguments.contains("--dark")
            let demo = CommandLine.arguments.contains("--demo")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                Snapshot.renderMenuBar(to: path, dark: dark, demo: demo)
                NSApp.terminate(nil)
            }
            return
        }

        if let index = CommandLine.arguments.firstIndex(of: "--snapshot") {
            let path = CommandLine.arguments.count > index + 1
                ? CommandLine.arguments[index + 1]
                : "build/snapshot.png"
            let popover = CommandLine.arguments.contains("--popover")
            let dark = CommandLine.arguments.contains("--dark")
            let size = Snapshot.parseSize() ?? CGSize(width: 780, height: 610)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                Snapshot.render(to: path, popover: popover, dark: dark, size: size)
                NSApp.terminate(nil)
            }
            return
        }

        UpdateManager.shared.start()

        if CommandLine.arguments.contains("--monitor") {
            Task { @MainActor in
                WindowManager.shared.show()
            }
        }
    }
}

@MainActor
enum Snapshot {
    /// Snapshot renders accept `--size 1470x930` so each responsive breakpoint
    /// can be inspected without resizing a real window.
    static func parseSize() -> CGSize? {
        guard let index = CommandLine.arguments.firstIndex(of: "--size"),
              CommandLine.arguments.count > index + 1 else { return nil }
        let parts = CommandLine.arguments[index + 1].lowercased().split(separator: "x")
        guard parts.count == 2,
              let width = Double(parts[0]),
              let height = Double(parts[1]),
              width > 0, height > 0 else { return nil }
        return CGSize(width: width, height: height)
    }

    static func render(to path: String, popover: Bool, dark: Bool, size: CGSize = CGSize(width: 780, height: 610)) {
        let store = MetricsStore.shared
        let view: AnyView

        if dark {
            NSApp.appearance = NSAppearance(named: .darkAqua)
        } else {
            NSApp.appearance = NSAppearance(named: .aqua)
        }
        Tokens.forceDark = dark

        if popover {
            view = AnyView(
                DashboardView(store: store)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            )
        } else {
            view = AnyView(
                MonitorView(store: store)
                    .frame(width: size.width, height: size.height)
            )
        }

        let renderer = ImageRenderer(content: view)
        renderer.scale = 2

        guard let cgImage = renderer.cgImage else {
            print("Snapshot failed: no image")
            return
        }

        write(cgImage, to: path)
    }

    static func renderMenuBar(to path: String, dark: Bool, demo: Bool = false) {
        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        Tokens.forceDark = dark

        let renderer = ImageRenderer(
            content: MenuBarPreview(store: .shared, dark: dark, demo: demo)
        )
        renderer.scale = 2

        guard let cgImage = renderer.cgImage else {
            print("Menu bar snapshot failed: no image")
            return
        }

        write(cgImage, to: path)
    }

    private static func write(_ cgImage: CGImage, to path: String) {
        let representation = NSBitmapImageRep(cgImage: cgImage)
        guard let data = representation.representation(using: .png, properties: [:]) else {
            print("Snapshot failed: no PNG data")
            return
        }

        let url = URL(fileURLWithPath: path)
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        do {
            try data.write(to: url)
            print("Wrote snapshot to \(url.path)")
        } catch {
            print("Snapshot write failed: \(error.localizedDescription)")
        }
    }
}
