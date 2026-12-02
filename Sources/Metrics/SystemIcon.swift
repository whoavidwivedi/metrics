import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// macOS draws the rounded-square artwork used throughout System Settings from
/// a symbol-plus-enclosure recipe. Apps can declare the same recipe in their own
/// `Info.plist` (`UTExportedTypeDeclarations` → `ISGraphicIconConfiguration`),
/// so asking `NSWorkspace` for these types returns icons produced by the system
/// renderer itself — the same geometry, gloss and shadow Apple uses, at every
/// scale and in both appearances.
enum MetricIcon: Equatable {
    case cpu
    case memory
    case disk
    case thermal(Double?)

    var identifier: String {
        switch self {
        case .cpu: return "cpu"
        case .memory: return "memory"
        case .disk: return "disk"
        case .thermal(let celsius):
            guard let celsius else { return "thermal" }
            if celsius >= 82 { return "thermal.hot" }
            if celsius >= 62 { return "thermal.warm" }
            return "thermal"
        }
    }

    var image: NSImage? {
        guard let type = UTType("com.whoavidwivedi.metrics.icon." + identifier) else { return nil }
        return NSWorkspace.shared.icon(for: type)
    }

    /// Only used before LaunchServices has registered the bundle's icon types.
    var fallbackSymbol: String {
        switch self {
        case .cpu: return "cpu.fill"
        case .memory: return "memorychip.fill"
        case .disk: return "internaldrive.fill"
        case .thermal: return "thermometer.medium"
        }
    }

    var fallbackTile: Accent.Tile {
        switch self {
        case .cpu: return Accent.cpuTile
        case .memory: return Accent.memoryTile
        case .disk: return Accent.diskTile
        case .thermal(let celsius): return Accent.thermalTile(celsius)
        }
    }
}

/// The metric glyph shown beside a title: the system-rendered icon when
/// available, otherwise a close hand-built approximation.
struct MetricGlyph: View {
    let icon: MetricIcon
    var size: CGFloat = 23

    var body: some View {
        if let image = icon.image {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [icon.fallbackTile.top, icon.fallbackTile.bottom],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay {
                    Image(systemName: icon.fallbackSymbol)
                        .font(.system(size: size * 0.5, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                }
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}
