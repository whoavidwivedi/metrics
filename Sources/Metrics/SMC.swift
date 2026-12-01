import Foundation
import IOKit

struct ThermalSnapshot: Equatable {
    var cpuCelsius: Double?
    var batteryCelsius: Double?
    var sensorCount: Int = 0
    var isAvailable = false

    static let unavailable = ThermalSnapshot()
}

/// Minimal SMC reader. The kernel struct is laid out as a fixed 80-byte record;
/// we address its fields by byte offset so Swift's field reordering can't bite us.
final class SMCTemperatureReader {
    private static let cpuKeys = [
        "Tp09", "Tp0T", "Tp01", "Tp05", "Tp0D", "Tp0b", "Tp0f", "Tp0H",
        "TC0P", "TC0D", "TC0E", "TC0F", "TC0H", "TC0J", "TC0K"
    ]
    private static let batteryKeys = ["TB0T", "TB1T", "TB2T"]

    private var connection: io_connect_t = 0
    private var service: io_service_t = 0

    private let structSize = 80
    private let resultOffset = 40
    private let data8Offset = 42
    private let keyInfoOffset = 28
    private let bytesOffset = 48
    private let smcSelector: UInt32 = 2

    init() {
        service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return }
        if IOServiceOpen(service, mach_task_self_, 0, &connection) != KERN_SUCCESS {
            IOObjectRelease(service)
            service = 0
            connection = 0
        }
    }

    deinit {
        if connection != 0 { IOServiceClose(connection) }
        if service != 0 { IOObjectRelease(service) }
    }

    var isOpen: Bool { connection != 0 }

    func read() -> ThermalSnapshot {
        guard isOpen else { return .unavailable }
        var cpuTemps: [Double] = []
        for key in Self.cpuKeys {
            if let value = temperature(for: key) {
                cpuTemps.append(value)
            }
        }
        var battery: Double?
        for key in Self.batteryKeys {
            if let value = temperature(for: key) {
                battery = value
                break
            }
        }
        return ThermalSnapshot(
            cpuCelsius: cpuTemps.max(),
            batteryCelsius: battery,
            sensorCount: cpuTemps.count,
            isAvailable: !cpuTemps.isEmpty
        )
    }

    // MARK: - SMC plumbing

    private struct KeyInfo {
        var size: UInt32
        var type: UInt32
        var attributes: UInt8
    }

    private func temperature(for key: String) -> Double? {
        guard let info = keyInfo(key), let bytes = readBytes(key: key, info: info) else { return nil }
        let type = fourCCString(info.type)
        var value: Double?

        if type == "flt ", bytes.count >= 4 {
            let bits = UInt32(bytes[0])
                | (UInt32(bytes[1]) << 8)
                | (UInt32(bytes[2]) << 16)
                | (UInt32(bytes[3]) << 24)
            let float = Float(bitPattern: bits)
            if float.isFinite { value = Double(float) }
        } else if type == "sp78", bytes.count >= 2 {
            let raw = Int16(bitPattern: (UInt16(bytes[0]) << 8) | UInt16(bytes[1]))
            value = Double(raw) / 256.0
        }

        guard let celsius = value, celsius > -20, celsius < 150 else { return nil }
        return celsius
    }

    private func keyInfo(_ key: String) -> KeyInfo? {
        let input = UnsafeMutableRawBufferPointer.allocate(byteCount: structSize, alignment: 4)
        let output = UnsafeMutableRawBufferPointer.allocate(byteCount: structSize, alignment: 4)
        defer {
            input.deallocate()
            output.deallocate()
        }
        input.initializeMemory(as: UInt8.self, repeating: 0)
        output.initializeMemory(as: UInt8.self, repeating: 0)

        // The SMC key field expects the four character code stored in native
        // (little-endian) order, matching the C ABI's raw UInt32 storage.
        input.storeBytes(of: fourCC(key), toByteOffset: 0, as: UInt32.self)
        input.storeBytes(of: UInt8(9), toByteOffset: data8Offset, as: UInt8.self)

        guard call(input: input, output: output) == KERN_SUCCESS,
              output.load(fromByteOffset: resultOffset, as: UInt8.self) == 0 else { return nil }

        return KeyInfo(
            size: output.load(fromByteOffset: keyInfoOffset, as: UInt32.self),
            type: output.load(fromByteOffset: keyInfoOffset + 4, as: UInt32.self),
            attributes: output.load(fromByteOffset: keyInfoOffset + 8, as: UInt8.self)
        )
    }

    private func readBytes(key: String, info: KeyInfo) -> [UInt8]? {
        guard info.size > 0, info.size <= 32 else { return nil }

        let input = UnsafeMutableRawBufferPointer.allocate(byteCount: structSize, alignment: 4)
        let output = UnsafeMutableRawBufferPointer.allocate(byteCount: structSize, alignment: 4)
        defer {
            input.deallocate()
            output.deallocate()
        }
        input.initializeMemory(as: UInt8.self, repeating: 0)
        output.initializeMemory(as: UInt8.self, repeating: 0)

        input.storeBytes(of: fourCC(key), toByteOffset: 0, as: UInt32.self)
        input.storeBytes(of: info.size, toByteOffset: keyInfoOffset, as: UInt32.self)
        input.storeBytes(of: info.type, toByteOffset: keyInfoOffset + 4, as: UInt32.self)
        input.storeBytes(of: info.attributes, toByteOffset: keyInfoOffset + 8, as: UInt8.self)
        input.storeBytes(of: UInt8(5), toByteOffset: data8Offset, as: UInt8.self)

        guard call(input: input, output: output) == KERN_SUCCESS,
              output.load(fromByteOffset: resultOffset, as: UInt8.self) == 0 else { return nil }

        return (0..<Int(info.size)).map { output.load(fromByteOffset: bytesOffset + $0, as: UInt8.self) }
    }

    private func call(input: UnsafeMutableRawBufferPointer, output: UnsafeMutableRawBufferPointer) -> kern_return_t {
        var outputSize = structSize
        return IOConnectCallStructMethod(
            connection,
            smcSelector,
            input.baseAddress,
            structSize,
            output.baseAddress,
            &outputSize
        )
    }

    private func fourCC(_ string: String) -> UInt32 {
        let chars = Array(string.utf8)
        guard chars.count == 4 else { return 0 }
        return (UInt32(chars[0]) << 24) | (UInt32(chars[1]) << 16) | (UInt32(chars[2]) << 8) | UInt32(chars[3])
    }

    private func fourCCString(_ value: UInt32) -> String {
        let bytes = [
            UInt8((value >> 24) & 0xff),
            UInt8((value >> 16) & 0xff),
            UInt8((value >> 8) & 0xff),
            UInt8(value & 0xff)
        ]
        return String(bytes: bytes, encoding: .ascii) ?? ""
    }
}
