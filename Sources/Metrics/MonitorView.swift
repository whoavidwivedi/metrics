import SwiftUI
import AppKit

/// Three presentations chosen from the window's content size. A big window gets
/// tall graphs, an ordinary window keeps the 2×2 dashboard, and anything too
/// small for a graph to read drops to numbers only.
struct MonitorLayout {
    enum SizeClass {
        case spacious
        case standard
        case condensed
    }

    let sizeClass: SizeClass
    let width: CGFloat
    let height: CGFloat

    init(size: CGSize) {
        width = size.width
        height = size.height
        if size.width >= 1080, size.height >= 800 {
            sizeClass = .spacious
        } else if size.width >= 580, size.height >= 520 {
            sizeClass = .standard
        } else {
            sizeClass = .condensed
        }
    }

    var showsCharts: Bool { sizeClass != .condensed }

    /// A short, wide window (the bottom half of a display) gets a single strip
    /// of four columns; a tall, narrow one gets a single stacked list. Every
    /// other compact window keeps the familiar 2×2 grid.
    var columns: Int {
        if sizeClass != .condensed { return 2 }
        if width >= 1040, height < 520 { return 4 }
        return width < 580 && height >= 640 ? 1 : 2
    }

    /// The smallest two-column cards need tighter type; the value would
    /// otherwise collide with the title at 440 pt wide.
    var tiny: Bool {
        columns == 2 && width < 540
    }

    /// A single stacked card is deliberately capped rather than stretched to
    /// fill the window, which would leave a number floating in empty space.
    var singleCardHeight: CGFloat {
        let available = height - padding * 2 - 44
        return min(180, max(128, (available - 3 * cardSpacing) / 4))
    }

    var padding: CGFloat {
        switch sizeClass {
        case .spacious: return 28
        case .standard: return 20
        case .condensed: return tiny ? 12 : 14
        }
    }

    var sectionSpacing: CGFloat {
        switch sizeClass {
        case .spacious: return 20
        case .standard: return 14
        case .condensed: return tiny ? 8 : 10
        }
    }

    var cardSpacing: CGFloat {
        switch sizeClass {
        case .spacious: return 18
        case .standard: return 14
        case .condensed: return tiny ? 8 : 10
        }
    }

    var headerTitleSize: CGFloat {
        switch sizeClass {
        case .spacious: return 30
        case .standard: return 22
        case .condensed: return tiny ? 15 : 16
        }
    }

    var headerSubtitleSize: CGFloat {
        switch sizeClass {
        case .spacious: return 13.5
        case .standard: return 12
        case .condensed: return tiny ? 10 : 10.5
        }
    }

    var iconSize: CGFloat {
        switch sizeClass {
        case .spacious: return 34
        case .standard: return 23
        case .condensed: return tiny ? 18 : 24
        }
    }

    var titleSize: CGFloat {
        switch sizeClass {
        case .spacious: return 15
        case .standard: return 12.5
        case .condensed: return tiny ? 11.5 : 13
        }
    }

    var detailSize: CGFloat {
        switch sizeClass {
        case .spacious: return 12
        case .standard: return 11
        case .condensed: return tiny ? 10.5 : 11
        }
    }

    var valueSize: CGFloat {
        switch sizeClass {
        case .spacious: return 56
        case .standard: return 26
        case .condensed: return tiny ? 30 : 44
        }
    }

    var unitSize: CGFloat {
        switch sizeClass {
        case .spacious: return 15
        case .standard: return 11
        case .condensed: return tiny ? 9.5 : 13
        }
    }

    var cardPadding: CGFloat {
        switch sizeClass {
        case .spacious: return 24
        case .standard: return 16
        case .condensed: return tiny ? 12 : 18
        }
    }

    var cardContentSpacing: CGFloat {
        switch sizeClass {
        case .spacious: return 16
        case .standard: return 12
        case .condensed: return 7
        }
    }

    var chartMinHeight: CGFloat {
        switch sizeClass {
        case .spacious: return min(190, max(120, (height - 560) / 2))
        case .standard: return 56
        case .condensed: return 0
        }
    }

    var legendSpacing: CGFloat {
        switch sizeClass {
        case .spacious: return 18
        case .standard: return 14
        case .condensed: return 0
        }
    }

    var footerSize: CGFloat {
        switch sizeClass {
        case .spacious: return 12
        case .standard: return 11
        case .condensed: return 11
        }
    }
}

struct MonitorView: View {
    @ObservedObject var store: MetricsStore
    @ObservedObject private var updates = UpdateManager.shared

    var body: some View {
        GeometryReader { proxy in
            let layout = MonitorLayout(size: proxy.size)

            VStack(alignment: .leading, spacing: layout.sectionSpacing) {
                header(layout)
                if updates.hasUpdate {
                    UpdateBanner(updates: updates)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                grid(layout)
                if layout.showsCharts {
                    footer(layout)
                }
            }
            .padding(layout.padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(Tokens.background)
        .animation(.smooth(duration: 0.24), value: updates.hasUpdate)
    }

    // MARK: - Header

    private func header(_ layout: MonitorLayout) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Metrics")
                    .font(.system(size: layout.headerTitleSize, weight: .semibold))
                    .foregroundStyle(Tokens.foreground)
                Text("\(store.chipName) · \(store.coreCount) cores · up \(Format.uptime(store.uptime))")
                    .font(.system(size: layout.headerSubtitleSize))
                    .foregroundStyle(Tokens.mutedForeground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer(minLength: 8)

            LiveBadge()
        }
    }

    // MARK: - Grid

    private func grid(_ layout: MonitorLayout) -> some View {
        Group {
            if layout.columns == 1 {
                VStack(spacing: layout.cardSpacing) {
                    cpuCard(layout).frame(maxHeight: layout.singleCardHeight)
                    memoryCard(layout).frame(maxHeight: layout.singleCardHeight)
                    diskCard(layout).frame(maxHeight: layout.singleCardHeight)
                    thermalCard(layout).frame(maxHeight: layout.singleCardHeight)
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: .infinity, alignment: .top)
            } else if layout.columns == 4 {
                HStack(spacing: layout.cardSpacing) {
                    cpuCard(layout)
                    memoryCard(layout)
                    diskCard(layout)
                    thermalCard(layout)
                }
                .frame(maxHeight: .infinity)
            } else {
                VStack(spacing: layout.cardSpacing) {
                    HStack(spacing: layout.cardSpacing) {
                        cpuCard(layout)
                        memoryCard(layout)
                    }
                    .frame(maxHeight: .infinity)

                    HStack(spacing: layout.cardSpacing) {
                        diskCard(layout)
                        thermalCard(layout)
                    }
                    .frame(maxHeight: .infinity)
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: - Cards

    private func cpuCard(_ layout: MonitorLayout) -> some View {
        let detail = layout.tiny
            ? ""
            : layout.showsCharts
                ? "Last 60 seconds"
                : "User \(Format.percent(store.cpu.user))% · System \(Format.percent(store.cpu.system))%"

        return MonitorCard(
            icon: .cpu,
            title: "CPU",
            value: "\(Format.percent(store.cpu.usage))",
            unit: "%",
            detail: detail,
            numericValue: store.cpu.usage,
            valueSize: layout.valueSize,
            unitSize: layout.unitSize,
            iconSize: layout.iconSize,
            titleSize: layout.titleSize,
            detailSize: layout.detailSize,
            padding: layout.cardPadding,
            spacing: layout.cardContentSpacing,
            centered: !layout.showsCharts
        ) {
            if layout.showsCharts {
                VStack(alignment: .leading, spacing: layout.legendSpacing) {
                    HistoryChart(
                        series: [
                            ChartSeries(values: store.cpuSystemHistory, color: Accent.cpuSystem),
                            ChartSeries(values: store.cpuUserHistory, color: Accent.cpu)
                        ],
                        fillOpacity: 0.8,
                        showsGrid: true,
                        lastSampleAt: store.lastSampleAt
                    )
                    .frame(minHeight: layout.chartMinHeight, maxHeight: .infinity)

                    HStack(spacing: layout.legendSpacing) {
                        LegendDot(color: Accent.cpu, text: "User \(Format.percent(store.cpu.user))%")
                        LegendDot(color: Accent.cpuSystem, text: "System \(Format.percent(store.cpu.system))%")
                        LegendDot(color: Tokens.seriesTertiary, text: "Idle \(Format.percent(store.cpu.idle))%")
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func memoryCard(_ layout: MonitorLayout) -> some View {
        let used = Format.parts(store.memory.used)
        return MonitorCard(
            icon: .memory,
            title: "Memory",
            value: used.0,
            unit: used.1,
            detail: layout.tiny
                ? ""
                : layout.showsCharts
                    ? (layout.width < 700
                        ? "\(Format.bytes(store.memory.total)) installed"
                        : "\(Format.bytes(store.memory.total)) installed · \(Format.bytes(store.memory.free)) free")
                    : "\(Format.bytes(store.memory.total)) installed",
            numericValue: Double(store.memory.used),
            valueSize: layout.valueSize,
            unitSize: layout.unitSize,
            iconSize: layout.iconSize,
            titleSize: layout.titleSize,
            detailSize: layout.detailSize,
            padding: layout.cardPadding,
            spacing: layout.cardContentSpacing,
            centered: !layout.showsCharts
        ) {
            if layout.showsCharts {
                VStack(alignment: .leading, spacing: layout.legendSpacing) {
                    HistoryChart(
                        series: [
                            ChartSeries(values: store.memoryAppHistory, color: Accent.memoryApp),
                            ChartSeries(values: store.memoryWiredHistory, color: Accent.memoryWired),
                            ChartSeries(values: store.memoryCompressedHistory, color: Accent.memoryCompressed)
                        ],
                        fillOpacity: 0.9,
                        showsGrid: true,
                        outline: Accent.memoryApp,
                        lastSampleAt: store.lastSampleAt
                    )
                    .frame(minHeight: layout.chartMinHeight, maxHeight: .infinity)

                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), alignment: .leading),
                            GridItem(.flexible(), alignment: .leading)
                        ],
                        spacing: 6
                    ) {
                        LegendDot(color: Accent.memoryApp, text: "App \(Format.bytes(store.memory.app))")
                        LegendDot(color: Accent.memoryWired, text: "Wired \(Format.bytes(store.memory.wired))")
                        LegendDot(color: Accent.memoryCompressed, text: "Compressed \(Format.bytes(store.memory.compressed))")
                        LegendDot(color: Tokens.seriesQuaternary, text: "Cached \(Format.bytes(store.memory.cached))")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func diskCard(_ layout: MonitorLayout) -> some View {
        let available = Format.parts(store.disk.available, fileStyle: true)
        let tint = Accent.diskColor(store.disk.fraction)
        return MonitorCard(
            icon: .disk,
            title: "Disk",
            value: available.0,
            unit: "\(available.1) free",
            detail: layout.tiny
                ? ""
                : layout.showsCharts
                    ? (layout.width < 700
                        ? "\(Format.percent(store.disk.fraction))% of \(Format.bytes(store.disk.total, fileStyle: true))"
                        : "\(Format.percent(store.disk.fraction))% of \(Format.bytes(store.disk.total, fileStyle: true)) used")
                    : "\(Format.percent(store.disk.fraction))% used",
            numericValue: Double(store.disk.available),
            valueSize: layout.valueSize,
            unitSize: layout.unitSize,
            iconSize: layout.iconSize,
            titleSize: layout.titleSize,
            detailSize: layout.detailSize,
            padding: layout.cardPadding,
            spacing: layout.cardContentSpacing,
            centered: !layout.showsCharts
        ) {
            if layout.showsCharts {
                VStack(alignment: .leading, spacing: layout.legendSpacing) {
                    HistoryChart(
                        series: [ChartSeries(values: store.diskHistory, color: tint)],
                        stacked: false,
                        lineWidth: 1.6,
                        fillOpacity: 0.24,
                        showsGrid: true,
                        lastSampleAt: store.lastSampleAt
                    )
                    .frame(minHeight: layout.chartMinHeight, maxHeight: .infinity)

                    HStack(spacing: layout.legendSpacing) {
                        LegendDot(color: tint, text: "Used \(Format.bytes(store.disk.used, fileStyle: true))")
                        LegendDot(color: Tokens.border, text: "Available \(Format.bytes(store.disk.available, fileStyle: true))", outlined: true)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func thermalCard(_ layout: MonitorLayout) -> some View {
        let celsius = store.thermal.cpuCelsius
        let detail: String
        if layout.tiny {
            detail = ""
        } else if !layout.showsCharts {
            if let battery = store.thermal.batteryCelsius {
                detail = "Battery \(Int(battery.rounded()))°C"
            } else {
                detail = celsius == nil ? "Unavailable" : "\(store.thermal.sensorCount) sensors"
            }
        } else if celsius == nil {
            detail = "Sensor unavailable"
        } else {
            detail = "CPU maximum · \(store.thermal.sensorCount) sensors"
        }

        return MonitorCard(
            icon: .thermal(celsius),
            title: layout.tiny ? "Temp" : "Temperature",
            value: celsius.map { "\(Int($0.rounded()))" } ?? "—",
            unit: "°C",
            detail: detail,
            numericValue: celsius,
            valueSize: layout.valueSize,
            unitSize: layout.unitSize,
            iconSize: layout.iconSize,
            titleSize: layout.titleSize,
            detailSize: layout.detailSize,
            padding: layout.cardPadding,
            spacing: layout.cardContentSpacing,
            centered: !layout.showsCharts
        ) {
            if layout.showsCharts {
                VStack(alignment: .leading, spacing: layout.legendSpacing == 18 ? 12 : 8) {
                    HistoryChart(
                        series: [ChartSeries(values: store.thermalHistory, color: Accent.thermal(celsius))],
                        stacked: false,
                        lineWidth: 1.6,
                        fillOpacity: 0.22,
                        showsGrid: true,
                        lastSampleAt: store.lastSampleAt,
                        tintForValue: { Accent.thermal(30 + $0 * 65) }
                    )
                    .frame(minHeight: layout.chartMinHeight, maxHeight: .infinity)

                    HStack(spacing: 6) {
                        Text("30°")
                        Spacer()
                        Text("95°")
                    }
                    .font(.system(size: 10))
                    .foregroundStyle(Tokens.mutedForeground)

                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), alignment: .leading),
                            GridItem(.flexible(), alignment: .leading)
                        ],
                        spacing: 6
                    ) {
                        LegendDot(color: Accent.thermal(celsius), text: "CPU max \(celsius.map { "\(Int($0.rounded()))°C" } ?? "—")")
                        LegendDot(color: Accent.thermal(store.thermal.batteryCelsius), text: "Battery \(store.thermal.batteryCelsius.map { "\(Int($0.rounded()))°C" } ?? "—")")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Footer

    private func footer(_ layout: MonitorLayout) -> some View {
        HStack(spacing: 8) {
            Text("Sampled once a second. Everything stays on this Mac.")
                .font(.system(size: layout.footerSize))
                .foregroundStyle(Tokens.mutedForeground)

            Spacer()

            FooterButton(title: "Activity Monitor", icon: "gauge.open.with.lines.needle.33percent") {
                NSWorkspace.shared.open(
                    URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
                )
            }
        }
    }
}
