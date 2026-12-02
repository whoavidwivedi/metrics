import SwiftUI
import AppKit

struct DashboardView: View {
    @ObservedObject var store: MetricsStore
    @ObservedObject private var updates = UpdateManager.shared

    var body: some View {
        VStack(spacing: 0) {
            header

            if updates.hasUpdate {
                UpdateBanner(updates: updates)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            VStack(spacing: 2) {
                cpuRow
                memoryRow
                diskRow
                thermalRow
            }
            .padding(.horizontal, 8)

            footer
        }
        .frame(width: 320)
        .background(Tokens.background)
        .animation(.smooth(duration: 0.24), value: updates.hasUpdate)
        .onAppear { store.refreshNow() }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Metrics")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Tokens.foreground)
                Text("\(store.chipName) · up \(Format.uptime(store.uptime))")
                    .font(.system(size: 11))
                    .foregroundStyle(Tokens.mutedForeground)
                    .lineLimit(1)
            }

            Spacer()

            LiveBadge()
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var cpuRow: some View {
        MetricRow(
            icon: .cpu,
            title: "CPU",
            value: "\(Format.percent(store.cpu.usage))",
            unit: "%",
            detail: "User \(Format.percent(store.cpu.user))% · System \(Format.percent(store.cpu.system))% · Idle \(Format.percent(store.cpu.idle))%",
            numericValue: store.cpu.usage,
        ) {
            HistoryChart(
                series: [
                    ChartSeries(values: store.cpuSystemHistory, color: Accent.cpuSystem),
                    ChartSeries(values: store.cpuUserHistory, color: Accent.cpu)
                ],
                fillOpacity: 0.8,
                lastSampleAt: store.lastSampleAt
            )
            .frame(height: 24)
        }
    }

    private var memoryRow: some View {
        let used = Format.parts(store.memory.used)
        return MetricRow(
            icon: .memory,
            title: "Memory",
            value: used.0,
            unit: used.1,
            detail: "\(Format.bytes(store.memory.total)) total · \(Format.bytes(store.memory.cached)) cached",
            numericValue: Double(store.memory.used),
        ) {
            HistoryChart(
                series: [
                    ChartSeries(values: store.memoryAppHistory, color: Accent.memoryApp),
                    ChartSeries(values: store.memoryWiredHistory, color: Accent.memoryWired),
                    ChartSeries(values: store.memoryCompressedHistory, color: Accent.memoryCompressed)
                ],
                fillOpacity: 0.9,
                outline: Accent.memoryApp,
                lastSampleAt: store.lastSampleAt
            )
            .frame(height: 24)
        }
    }

    private var diskRow: some View {
        let available = Format.parts(store.disk.available, fileStyle: true)
        return MetricRow(
            icon: .disk,
            title: "Disk",
            value: available.0,
            unit: "\(available.1) free",
            detail: "\(Format.percent(store.disk.fraction))% used of \(Format.bytes(store.disk.total, fileStyle: true))",
            numericValue: Double(store.disk.available),
        ) {
            HistoryChart(
                series: [ChartSeries(values: store.diskHistory, color: Accent.diskColor(store.disk.fraction))],
                stacked: false,
                lineWidth: 1.5,
                fillOpacity: 0.22,
                lastSampleAt: store.lastSampleAt
            )
            .frame(height: 24)
        }
    }

    private var thermalRow: some View {
        let celsius = store.thermal.cpuCelsius
        let detail: String
        if let battery = store.thermal.batteryCelsius {
            detail = "\(store.thermal.sensorCount) sensors · Battery \(Int(battery.rounded())) °C"
        } else if celsius != nil {
            detail = "\(store.thermal.sensorCount) sensors"
        } else {
            detail = "Temperature sensor unavailable"
        }

        return MetricRow(
            icon: .thermal(celsius),
            title: "Temperature",
            value: celsius.map { "\(Int($0.rounded()))" } ?? "—",
            unit: "°C",
            detail: detail,
            numericValue: celsius,
        ) {
            HistoryChart(
                series: [ChartSeries(values: store.thermalHistory, color: Accent.thermal(celsius))],
                stacked: false,
                lineWidth: 1.5,
                fillOpacity: 0.22,
                lastSampleAt: store.lastSampleAt,
                tintForValue: { Accent.thermal(30 + $0 * 65) }
            )
            .frame(height: 24)
        }
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Divider()
                .overlay(Tokens.border)
                .padding(.horizontal, 12)
                .padding(.top, 6)

            HStack(spacing: 4) {
                FooterButton(title: "Monitor", icon: "macwindow") {
                    WindowManager.shared.show()
                }

                Spacer(minLength: 4)

                FooterIconButton(icon: "gearshape") {
                    AppMenu.shared.show()
                }

                FooterButton(title: "Quit") {
                    NSApp.terminate(nil)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }
}
