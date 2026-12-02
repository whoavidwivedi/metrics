import SwiftUI
import AppKit

/// One layer of a history chart. Values are normalized to 0…1.
struct ChartSeries: Equatable {
    var values: [Double]
    var color: Color
}

/// A scrolling history chart. Series can be stacked (CPU's user + system,
/// memory's app + wired + compressed) or drawn on their own (disk, thermal).
/// The newest sample sits at the right edge the moment it is captured, then the
/// whole curve drifts left across the sampling interval, so the next sample
/// arrives exactly where the previous one has scrolled to.
struct HistoryChart: View {
    var series: [ChartSeries]
    var stacked = true
    var lineWidth: CGFloat = 1.4
    var fillOpacity: Double = 0.85
    var showsBaseline = true
    var showsGrid = false
    /// Optional stroke color for the top edge when the stacked series end on a
    /// pale layer that would otherwise disappear into the fill.
    var outline: Color?
    /// Timestamp of the newest entry in the series.
    var lastSampleAt: Date?
    var sampleInterval: TimeInterval = 1
    /// Optional per-value color, used by the thermal chart so the line warms
    /// from green to orange to red as it crosses the thresholds.
    var tintForValue: ((Double) -> Color)?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            Canvas { context, size in
                var context = context
                draw(&context, size: size, phase: phase(at: timeline.date))
            }
        }
    }

    /// 0 right after a sample, approaching 1 just before the next one.
    private func phase(at date: Date) -> Double {
        guard let lastSampleAt else { return 0 }
        let elapsed = date.timeIntervalSince(lastSampleAt)
        return min(max(elapsed / sampleInterval, 0), 1)
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize, phase: Double) {
        guard size.width > 1, size.height > 1, let first = series.first else { return }

        if showsGrid {
            for fraction in [0.25, 0.5, 0.75] {
                var line = Path()
                let y = size.height * CGFloat(fraction)
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(line, with: .color(Tokens.border.opacity(0.7)), lineWidth: 0.75)
            }
        }

        if showsBaseline {
            var baseline = Path()
            baseline.move(to: CGPoint(x: 0, y: size.height - 0.5))
            baseline.addLine(to: CGPoint(x: size.width, y: size.height - 0.5))
            context.stroke(baseline, with: .color(Tokens.border), lineWidth: 1)
        }

        let count = first.values.count
        guard count > 1 else { return }

        let inset: CGFloat = 2
        let usable = max(0, size.height - inset * 2)
        let step = size.width / CGFloat(count - 1)
        let shift = CGFloat(phase) * step

        func x(_ index: Int) -> CGFloat { CGFloat(index) * step - shift }
        func y(_ value: Double) -> CGFloat {
            size.height - inset - CGFloat(min(max(value, 0), 1)) * usable
        }

        var cumulative = [Double](repeating: 0, count: count)

        for layer in series {
            var upper = [Double](repeating: 0, count: count)
            for index in 0..<count {
                let value = index < layer.values.count ? min(max(layer.values[index], 0), 1) : 0
                upper[index] = (stacked ? cumulative[index] : 0) + value
            }

            var area = Path()
            area.move(to: CGPoint(x: x(0), y: y(upper[0])))
            for index in 1..<count {
                area.addLine(to: CGPoint(x: x(index), y: y(upper[index])))
            }
            area.addLine(to: CGPoint(x: size.width, y: y(upper[count - 1])))
            area.addLine(to: CGPoint(x: size.width, y: y(cumulative[count - 1])))
            for index in stride(from: count - 1, through: 0, by: -1) {
                area.addLine(to: CGPoint(x: x(index), y: y(cumulative[index])))
            }
            area.closeSubpath()

            let fill = tintForValue.map { $0(upper[count - 1]) } ?? layer.color
            context.fill(area, with: .color(fill.opacity(fillOpacity)))

            cumulative = upper
        }

        let lineColor = tintForValue.map { $0(cumulative[count - 1]) } ?? outline ?? (series.last?.color ?? Tokens.foreground)
        let stroke = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
        let tip = CGPoint(x: size.width, y: y(cumulative[count - 1]))

        if let tintForValue {
            for index in 0..<(count - 1) {
                var segment = Path()
                segment.move(to: CGPoint(x: x(index), y: y(cumulative[index])))
                segment.addLine(to: CGPoint(x: x(index + 1), y: y(cumulative[index + 1])))
                context.stroke(segment, with: .color(tintForValue(cumulative[index])), style: stroke)
            }
            var tail = Path()
            tail.move(to: CGPoint(x: x(count - 1), y: y(cumulative[count - 1])))
            tail.addLine(to: tip)
            context.stroke(tail, with: .color(tintForValue(cumulative[count - 1])), style: stroke)
        } else {
            var line = Path()
            line.move(to: CGPoint(x: x(0), y: y(cumulative[0])))
            for index in 1..<count {
                line.addLine(to: CGPoint(x: x(index), y: y(cumulative[index])))
            }
            line.addLine(to: tip)
            context.stroke(line, with: .color(lineColor), style: stroke)
        }

        let dot = Path(ellipseIn: CGRect(x: tip.x - 3.4, y: tip.y - 1.8, width: 3.6, height: 3.6))
        context.fill(dot, with: .color(lineColor))
    }
}


struct LiveBadge: View {
    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(Accent.green)
                .frame(width: 5, height: 5)
            Text("Live")
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(Tokens.mutedForeground)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .overlay(
            Capsule().strokeBorder(Tokens.border, lineWidth: 1)
        )
    }
}

struct MetricRow<Detail: View>: View {
    let icon: MetricIcon
    let title: String
    let value: String
    var unit: String?
    let detail: String
    /// Underlying quantity, used only to tell whether the displayed value is
    /// ticking up or down so the digits roll in the matching direction.
    var numericValue: Double?
    @ViewBuilder var content: () -> Detail

    @State private var isHovering = false
    @State private var previousNumericValue: Double?

    private var countsDown: Bool {
        guard let numericValue, let previousNumericValue else { return false }
        return numericValue < previousNumericValue
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                MetricGlyph(icon: icon)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Tokens.foreground)
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(Tokens.mutedForeground)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 6)

                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(value)
                        .font(Tokens.valueFont(21))
                        .monospacedDigit()
                        .foregroundStyle(Tokens.foreground)
                        .lineLimit(1)
                        .contentTransition(.numericText(countsDown: countsDown))
                    if let unit {
                        Text(unit)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Tokens.mutedForeground)
                            .lineLimit(1)
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
                .animation(.smooth(duration: 0.5), value: value)
                .onChange(of: numericValue) { _, newValue in
                    previousNumericValue = newValue
                }
            }

            content()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovering ? Tokens.muted.opacity(0.7) : .clear)
        )
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
    }
}

struct MonitorCard<Content: View>: View {
    let icon: MetricIcon
    let title: String
    let value: String
    let unit: String
    let detail: String
    /// Underlying quantity, used only to pick the digit roll direction.
    var numericValue: Double?
    var valueSize: CGFloat = 26
    var valueWeight: Font.Weight = .semibold
    var unitSize: CGFloat = 11
    var iconSize: CGFloat = 23
    var titleSize: CGFloat = 12.5
    var detailSize: CGFloat = 11
    var padding: CGFloat = 16
    var spacing: CGFloat = 12
    /// Numbers-only layout for very small windows: the single row is centered
    /// in the card instead of hugging the top edge.
    var centered = false
    @ViewBuilder var content: () -> Content

    @State private var previousNumericValue: Double?

    private var countsDown: Bool {
        guard let numericValue, let previousNumericValue else { return false }
        return numericValue < previousNumericValue
    }

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            if centered {
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                MetricGlyph(icon: icon, size: iconSize)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: titleSize, weight: .semibold))
                        .foregroundStyle(Tokens.foreground)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    if !detail.isEmpty {
                        Text(detail)
                            .font(.system(size: detailSize))
                            .foregroundStyle(Tokens.mutedForeground)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }

                Spacer(minLength: 6)

                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(value)
                        .font(.system(size: valueSize, weight: valueWeight))
                        .monospacedDigit()
                        .foregroundStyle(Tokens.foreground)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .contentTransition(.numericText(countsDown: countsDown))
                    Text(unit)
                        .font(.system(size: unitSize, weight: .medium))
                        .foregroundStyle(Tokens.mutedForeground)
                        .lineLimit(1)
                }
                .layoutPriority(1)
                .animation(.smooth(duration: 0.5), value: value)
                .onChange(of: numericValue) { _, newValue in
                    previousNumericValue = newValue
                }
            }

            content()

            Spacer(minLength: 0)
        }
        .padding(padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: Tokens.cardRadius, style: .continuous)
                .fill(Tokens.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.cardRadius, style: .continuous)
                .strokeBorder(Tokens.border, lineWidth: 1)
        )
    }
}

struct LegendDot: View {
    let color: Color
    let text: String
    var outlined = false

    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(outlined ? .clear : color)
                .overlay(
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .strokeBorder(outlined ? color : .clear, lineWidth: 1)
                )
                .frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(Tokens.mutedForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .allowsTightening(true)
        }
    }
}

/// A single, quiet row that appears only when a newer release exists. It keeps
/// the update action in context instead of sending people to GitHub.
struct UpdateBanner: View {
    @ObservedObject var updates: UpdateManager

    private var isWorking: Bool {
        updates.activity == .downloading || updates.activity == .installing
    }

    private var title: String {
        if updates.failure != nil {
            return "Couldn’t update"
        }
        switch updates.activity {
        case .downloading:
            return "Downloading update"
        case .installing:
            return "Installing update"
        default:
            return "Update available"
        }
    }

    private var detail: String {
        if let failure = updates.failure {
            return failure
        }
        guard let update = updates.availableUpdate else {
            return "A newer version is available."
        }
        switch updates.activity {
        case .downloading:
            return "Metrics \(update.version) · verifying download"
        case .installing:
            return "Metrics \(update.version) · restarting"
        default:
            return "Metrics \(update.version) is ready to install."
        }
    }

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: updates.failure == nil ? "arrow.down.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Tokens.foreground)
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Tokens.foreground)
                Text(detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Tokens.mutedForeground)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }

            Spacer(minLength: 4)

            if isWorking {
                ProgressView()
                    .controlSize(.small)
                    .tint(Tokens.mutedForeground)
                    .scaleEffect(0.8)
            } else {
                Button(updates.failure == nil ? "Update" : "Try Again") {
                    updates.installAvailableUpdate()
                }
                .buttonStyle(UpdateButtonStyle())
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Tokens.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Tokens.border, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}

private struct UpdateButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Tokens.background)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Tokens.foreground.opacity(configuration.isPressed ? 0.78 : 1))
            )
            .contentShape(Rectangle())
    }
}

struct FooterIconButton: View {
    let icon: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(isHovering ? Tokens.foreground : Tokens.mutedForeground)
                .frame(width: 22, height: 20)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isHovering ? Tokens.muted : .clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
    }
}

struct FooterButton: View {
    let title: String
    var icon: String?
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 10, weight: .medium))
                }
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
            }
            .foregroundStyle(isHovering ? Tokens.foreground : Tokens.mutedForeground)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isHovering ? Tokens.muted : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
    }
}
