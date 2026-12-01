import SwiftUI
import AppKit

/// Design tokens taken from the shadcn neutral preset (base-mira):
/// white / near-black surfaces, gray borders, grayscale chart series, 10pt radius.
enum Tokens {
    static let radius: CGFloat = 10
    static let cardRadius: CGFloat = 12

    /// Used only by the offscreen snapshot renderer, which does not inherit the
    /// app's appearance the way a real window does.
    static var forceDark = false

    private static func isDark(_ appearance: NSAppearance) -> Bool {
        forceDark || appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    static func dynamic(_ light: NSColor, _ dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            isDark(appearance) ? dark : light
        }
    }

    static func hex(_ value: UInt32, alpha: CGFloat = 1) -> NSColor {
        NSColor(
            srgbRed: CGFloat((value >> 16) & 0xff) / 255,
            green: CGFloat((value >> 8) & 0xff) / 255,
            blue: CGFloat(value & 0xff) / 255,
            alpha: alpha
        )
    }

    static let backgroundNSColor = dynamic(.white, hex(0x0A0A0A))
    static let cardNSColor = dynamic(.white, hex(0x171717))

    static let background = Color(nsColor: backgroundNSColor)
    static let card = Color(nsColor: cardNSColor)
    static let foreground = Color(nsColor: dynamic(hex(0x0A0A0A), hex(0xFAFAFA)))
    static let mutedForeground = Color(nsColor: dynamic(hex(0x737373), hex(0xA3A3A3)))
    static let muted = Color(nsColor: dynamic(hex(0xF5F5F5), hex(0x262626)))
    static let border = Color(nsColor: dynamic(hex(0xE5E5E5), NSColor(white: 1, alpha: 0.10)))
    static let destructive = Color(nsColor: dynamic(hex(0xE7000B), hex(0xFF6467)))

    // Grayscale chart series, inverted for contrast in dark mode.
    static let seriesPrimary = Color(nsColor: dynamic(hex(0x404040), hex(0xD4D4D4)))
    static let seriesSecondary = Color(nsColor: dynamic(hex(0x737373), hex(0xA3A3A3)))
    static let seriesTertiary = Color(nsColor: dynamic(hex(0xA3A3A3), hex(0x737373)))
    static let seriesQuaternary = Color(nsColor: dynamic(hex(0xD4D4D4), hex(0x525252)))

    static func valueFont(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold)
    }
}

/// Semantic accents for the data itself. Values stay neutral; only the marks
/// that describe a reading carry color, so the window still reads like a
/// system utility rather than a rainbow dashboard.
enum Accent {
    // A deliberately narrow cool range — azure through periwinkle to lilac —
    // so each metric reads as one object with parts instead of a rainbow.
    private static let azure = Color(nsColor: Tokens.dynamic(Tokens.hex(0x2E7CF6), Tokens.hex(0x4A93FF)))
    private static let periwinkle = Color(nsColor: Tokens.dynamic(Tokens.hex(0x7F77F2), Tokens.hex(0x918AFF)))
    private static let lilac = Color(nsColor: Tokens.dynamic(Tokens.hex(0x9E8CFA), Tokens.hex(0xA99CFF)))

    static let cpu = azure
    static let cpuSystem = periwinkle
    static let memoryApp = Color(nsColor: Tokens.dynamic(Tokens.hex(0x635BF0), Tokens.hex(0x756DFF)))
    static let memoryWired = Color(nsColor: Tokens.dynamic(Tokens.hex(0x2E9DFF), Tokens.hex(0x44A9FF)))
    static let memoryCompressed = lilac

    static let green = Color(nsColor: Tokens.dynamic(Tokens.hex(0x34C759), Tokens.hex(0x30D158)))
    static let orange = Color(nsColor: Tokens.dynamic(Tokens.hex(0xFF9500), Tokens.hex(0xFF9F0A)))
    static let red = Color(nsColor: Tokens.dynamic(Tokens.hex(0xFF3B30), Tokens.hex(0xFF453A)))
    static let teal = Color(nsColor: Tokens.dynamic(Tokens.hex(0x1BA7B8), Tokens.hex(0x35C2D6)))

    /// A disk that is filling up warms from teal to orange to red.
    static func diskColor(_ fraction: Double) -> Color {
        if fraction >= 0.9 { return red }
        if fraction >= 0.8 { return orange }
        return teal
    }

    /// Green until the machine is genuinely warm, then orange and red. The
    /// thresholds mirror the thermal ranges people already know from Activity
    /// Monitor instead of shading the whole normal range amber.
    static func thermal(_ celsius: Double?) -> Color {
        guard let celsius else { return Tokens.mutedForeground }
        if celsius >= 82 { return red }
        if celsius >= 62 { return orange }
        return green
    }

    /// System Settings-style icon tile: a rounded square with a soft gradient
    /// and a white glyph, the way macOS labels its own settings rows.
    struct Tile {
        var top: Color
        var bottom: Color
    }

    static let cpuTile = Tile(
        top: Color(nsColor: Tokens.hex(0x4CA1F8)),
        bottom: Color(nsColor: Tokens.hex(0x3E8DE6))
    )

    static let memoryTile = Tile(
        top: Color(nsColor: Tokens.hex(0x7C7AFF)),
        bottom: Color(nsColor: Tokens.hex(0x5B57E6))
    )

    static let diskTile = Tile(
        top: Color(nsColor: Tokens.hex(0xABABB0)),
        bottom: Color(nsColor: Tokens.hex(0x94949A))
    )

    private static let coolTile = Tile(
        top: Color(nsColor: Tokens.hex(0x5CD977)),
        bottom: Color(nsColor: Tokens.hex(0x2FBF4E))
    )

    private static let warmTile = Tile(
        top: Color(nsColor: Tokens.hex(0xFFB24D)),
        bottom: Color(nsColor: Tokens.hex(0xF08A00))
    )

    private static let hotTile = Tile(
        top: Color(nsColor: Tokens.hex(0xFF6B60)),
        bottom: Color(nsColor: Tokens.hex(0xE5342A))
    )

    static func thermalTile(_ celsius: Double?) -> Tile {
        guard let celsius else { return diskTile }
        if celsius >= 82 { return hotTile }
        if celsius >= 62 { return warmTile }
        return coolTile
    }
}
