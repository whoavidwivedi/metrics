import Foundation
import SwiftUI
import Darwin

struct CPUSnapshot: Equatable {
    var usage: Double = 0
    var user: Double = 0
    var system: Double = 0
    var idle: Double = 1
}

struct MemorySnapshot: Equatable {
    var total: UInt64 = 0
    var used: UInt64 = 0
    var app: UInt64 = 0
    var wired: UInt64 = 0
    var compressed: UInt64 = 0
    var cached: UInt64 = 0

    var fraction: Double { total > 0 ? min(1, Double(used) / Double(total)) : 0 }
    var appFraction: Double { fraction(of: app) }
    var wiredFraction: Double { fraction(of: wired) }
    var compressedFraction: Double { fraction(of: compressed) }
    var free: UInt64 { total > used ? total - used : 0 }

    private func fraction(of bytes: UInt64) -> Double {
        total > 0 ? min(1, Double(bytes) / Double(total)) : 0
    }
}

struct DiskSnapshot: Equatable {
    var total: UInt64 = 0
    var available: UInt64 = 0
    var used: UInt64 = 0

    var fraction: Double { total > 0 ? min(1, Double(used) / Double(total)) : 0 }
}

private struct CPUTicks {
    var user: UInt32
    var system: UInt32
    var idle: UInt32
    var nice: UInt32
}

private final class CPUUsageSampler {
    private var previous: CPUTicks?

    func prime() {
        previous = readTicks()
    }

    func sample() -> CPUSnapshot {
        guard let current = readTicks() else { return CPUSnapshot() }
        defer { previous = current }
        guard let last = previous else { return CPUSnapshot() }

        let user = Double(current.user &- last.user)
        let system = Double(current.system &- last.system)
        let idle = Double(current.idle &- last.idle)
        let nice = Double(current.nice &- last.nice)
        let total = user + system + idle + nice
        guard total > 0 else { return CPUSnapshot() }

        let used = user + system + nice
        return CPUSnapshot(
            usage: min(1, used / total),
            user: min(1, (user + nice) / total),
            system: min(1, system / total),
            idle: min(1, idle / total)
        )
    }

    private func readTicks() -> CPUTicks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(
            MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        return withUnsafeBytes(of: info.cpu_ticks) { raw in
            let values = raw.bindMemory(to: UInt32.self)
            return CPUTicks(user: values[0], system: values[1], idle: values[2], nice: values[3])
        }
    }
}

@MainActor
final class MetricsStore: ObservableObject {
    static let shared = MetricsStore()

    @Published private(set) var cpu = CPUSnapshot()
    @Published private(set) var memory = MemorySnapshot()
    @Published private(set) var disk = DiskSnapshot()
    @Published private(set) var thermal = ThermalSnapshot.unavailable

    @Published private(set) var cpuHistory: [Double] = []
    @Published private(set) var cpuUserHistory: [Double] = []
    @Published private(set) var cpuSystemHistory: [Double] = []
    @Published private(set) var memoryAppHistory: [Double] = []
    @Published private(set) var memoryWiredHistory: [Double] = []
    @Published private(set) var memoryCompressedHistory: [Double] = []
    @Published private(set) var diskHistory: [Double] = []
    @Published private(set) var thermalHistory: [Double] = []
    @Published private(set) var menuBarImage = MenuBarGraph.image(values: [])
    @Published private(set) var uptime: TimeInterval = 0
    @Published private(set) var lastSampleAt = Date()

    let chipName: String
    let coreCount: Int

    private let cpuSampler = CPUUsageSampler()
    private let smc = SMCTemperatureReader()
    private var timer: Timer?
    private var ticks = 0

    private let historyLength = 60

    private init() {
        chipName = Self.sysctlString("machdep.cpu.brand_string") ?? "Mac"
        coreCount = ProcessInfo.processInfo.processorCount
        uptime = ProcessInfo.processInfo.systemUptime
        cpuSampler.prime()
        thermal = smc.read()
        memory = Self.readMemory()
        disk = Self.readDisk()
        start()
    }

    func refreshNow() {
        // Fired when the popover or monitor window appears. Refresh the slower
        // readings without inserting a history sample, so the graph keeps
        // scrolling on its own one-second cadence instead of jumping.
        memory = Self.readMemory()
        disk = Self.readDisk()
        uptime = ProcessInfo.processInfo.systemUptime
    }

    private func start() {
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        cpu = cpuSampler.sample()
        memory = Self.readMemory()
        disk = Self.readDisk()
        uptime = ProcessInfo.processInfo.systemUptime

        if ticks % 3 == 0 || !thermal.isAvailable {
            thermal = smc.read()
        }

        push(cpu.usage, into: &cpuHistory)
        push(cpu.user, into: &cpuUserHistory)
        push(cpu.system, into: &cpuSystemHistory)
        push(memory.appFraction, into: &memoryAppHistory)
        push(memory.wiredFraction, into: &memoryWiredHistory)
        push(memory.compressedFraction, into: &memoryCompressedHistory)
        push(disk.fraction, into: &diskHistory)
        push(thermalNormalized, into: &thermalHistory)
        menuBarImage = MenuBarGraph.image(values: cpuHistory)
        lastSampleAt = Date()

        ticks += 1
    }

    private var thermalNormalized: Double {
        guard let celsius = thermal.cpuCelsius else { return 0 }
        return min(max((celsius - 30) / 65, 0), 1)
    }

    private func push(_ value: Double, into history: inout [Double]) {
        let clamped = min(max(value, 0), 1)
        if history.isEmpty {
            // Fill the window once so the chart can scroll continuously from
            // the first second instead of stretching as points accumulate.
            history = Array(repeating: clamped, count: historyLength)
            return
        }
        history.append(clamped)
        if history.count > historyLength {
            history.removeFirst(history.count - historyLength)
        }
    }

    // MARK: - System counters

    static func readMemory() -> MemorySnapshot {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return MemorySnapshot() }

        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let page = UInt64(pageSize)

        let internalPages = UInt64(stats.internal_page_count)
        let purgeablePages = UInt64(stats.purgeable_count)
        let app = (internalPages > purgeablePages ? internalPages - purgeablePages : 0) * page
        let wired = UInt64(stats.wire_count) * page
        let compressed = UInt64(stats.compressor_page_count) * page
        let cached = (UInt64(stats.external_page_count) + purgeablePages) * page
        let total = ProcessInfo.processInfo.physicalMemory
        let used = min(total, app + wired + compressed)

        return MemorySnapshot(
            total: total,
            used: used,
            app: app,
            wired: wired,
            compressed: compressed,
            cached: cached
        )
    }

    static func readDisk() -> DiskSnapshot {
        let url = URL(fileURLWithPath: "/")
        guard let values = try? url.resourceValues(
            forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        ), let total = values.volumeTotalCapacity, total > 0 else { return DiskSnapshot() }

        let totalBytes = UInt64(total)
        let available = UInt64(max(0, values.volumeAvailableCapacityForImportantUsage ?? 0))
        return DiskSnapshot(
            total: totalBytes,
            available: available,
            used: totalBytes > available ? totalBytes - available : 0
        )
    }

    static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }
}

enum Format {
    static func bytes(_ value: UInt64, fileStyle: Bool = false) -> String {
        let parts = self.parts(value, fileStyle: fileStyle)
        return "\(parts.0) \(parts.1)"
    }

    /// Splits a byte count into a headline number and its unit. Memory uses
    /// binary gigabytes like Activity Monitor; disks use decimal like Finder.
    static func parts(_ value: UInt64, fileStyle: Bool = false) -> (String, String) {
        let gigabyte = fileStyle ? 1_000_000_000.0 : 1_073_741_824.0
        let megabyte = fileStyle ? 1_000_000.0 : 1_048_576.0
        let gigabytes = Double(value) / gigabyte

        if gigabytes >= 1 {
            let digits = gigabytes >= 100 ? 0 : 1
            var text = String(format: "%.\(digits)f", gigabytes)
            // Memory keeps its decimal so the headline never changes width
            // between "5 GB" and "5.1 GB"; disk sizes read like Finder.
            if fileStyle, text.hasSuffix(".0") { text.removeLast(2) }
            return (text, "GB")
        }

        let megabytes = Double(value) / megabyte
        return (String(format: "%.0f", megabytes), "MB")
    }

    static func percent(_ fraction: Double) -> Int {
        Int((min(max(fraction, 0), 1) * 100).rounded())
    }

    static func uptime(_ interval: TimeInterval) -> String {
        let seconds = Int(interval)
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let minutes = (seconds % 3_600) / 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }
}

enum MenuBarGraph {
    /// A 24 × 13 pt template sparkline. Half a minute of samples is enough to
    /// show the shape of the load without turning into noise at this size.
    private static let canvas = NSSize(width: 24, height: 13)
    private static let sampleCount = 30
    private static let inset: CGFloat = 1.2

    static func image(values: [Double]) -> NSImage {
        let image = NSImage(size: canvas, flipped: false) { _ in
            var samples = Array(values.suffix(sampleCount))
            if samples.isEmpty { samples = [0] }
            if samples.count == 1 { samples.append(samples[0]) }

            let baseline = inset
            let top = canvas.height - inset
            let stepX = (canvas.width - inset * 2) / CGFloat(samples.count - 1)
            let points = samples.enumerated().map { index, value in
                let level = CGFloat(min(max(value, 0), 1))
                return CGPoint(
                    x: inset + CGFloat(index) * stepX,
                    y: baseline + level * (top - baseline)
                )
            }

            let line = NSBezierPath()
            line.lineWidth = 1.25
            line.lineJoinStyle = .round
            line.lineCapStyle = .round
            line.move(to: points[0])

            if points.count > 2 {
                for index in 1 ..< points.count - 1 {
                    let control = points[index]
                    let start = line.currentPoint
                    let midpoint = CGPoint(
                        x: (control.x + points[index + 1].x) / 2,
                        y: (control.y + points[index + 1].y) / 2
                    )
                    // Convert the quadratic through `control` into the cubic
                    // NSBezierPath expects.
                    let firstControl = CGPoint(
                        x: start.x + (control.x - start.x) * 2 / 3,
                        y: start.y + (control.y - start.y) * 2 / 3
                    )
                    let secondControl = CGPoint(
                        x: midpoint.x + (control.x - midpoint.x) * 2 / 3,
                        y: midpoint.y + (control.y - midpoint.y) * 2 / 3
                    )
                    line.curve(
                        to: midpoint,
                        controlPoint1: firstControl,
                        controlPoint2: secondControl
                    )
                }
            }
            line.line(to: points[points.count - 1])

            let area = line.copy() as! NSBezierPath
            area.line(to: CGPoint(x: points[points.count - 1].x, y: baseline))
            area.line(to: CGPoint(x: points[0].x, y: baseline))
            area.close()

            NSColor.black.withAlphaComponent(0.24).setFill()
            area.fill()
            NSColor.black.setStroke()
            line.stroke()

            let last = points[points.count - 1]
            NSColor.black.setFill()
            NSBezierPath(
                ovalIn: NSRect(x: last.x - 1, y: last.y - 1, width: 2, height: 2)
            ).fill()

            return true
        }
        image.isTemplate = true
        return image
    }
}
