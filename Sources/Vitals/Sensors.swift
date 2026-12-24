import Foundation
import IOKit
import SMC

struct Battery: Equatable {
    var charge: Int
    var isPluggedIn: Bool
    var isCharging: Bool
    var minutesLeft: Int?
    var cycles: Int?
    var health: Double?
    var temperature: Double?
}

struct Snapshot {
    var cpuTemperature: Double?
    var gpuTemperature: Double?
    var ssdTemperature: Double?
    var cpuLoad: Double?
    var gpuLoad: Double?
    var memoryUsed: Int64?
    var storageFree: Int64?
    var storageTotal: Int64?
    /// Speed of each fan in rpm. Empty on Macs without fans.
    var fans: [Double] = []
    var watts: Double?
    var battery: Battery?
}

/// An actor because the controller takes tens of milliseconds to answer, too long for the main thread.
actor Sensors {
    // Undocumented prefixes, checked on an M5 Pro by loading the CPU and GPU separately.
    private let cpuKeys, gpuKeys, ssdKeys, batteryKeys: [UInt32]
    private var lastTicks: [UInt32]?

    init() async {
        let keys = (0..<smc_key_count()).map(smc_key_at)
        cpuKeys = select("Tp", from: keys)
        gpuKeys = select("Tg", from: keys)
        ssdKeys = select("TH0", from: keys)
        batteryKeys = select("TB", from: keys)
        lastTicks = cpuTicks()
    }

    func read() -> Snapshot {
        var snapshot = Snapshot()
        snapshot.cpuTemperature = hottest(cpuKeys.map(smc_read))
        snapshot.gpuTemperature = hottest(gpuKeys.map(smc_read))
        snapshot.ssdTemperature = hottest(ssdKeys.map(smc_read))
        snapshot.gpuLoad = readGPULoad()
        snapshot.memoryUsed = readMemoryUsed()
        snapshot.watts = value("PSTR")
        snapshot.fans = (0..<Int(value("FNum") ?? 0)).compactMap { value("F\($0)Ac") }

        let ticks = cpuTicks()
        if let lastTicks, let ticks { snapshot.cpuLoad = load(from: lastTicks, to: ticks) }
        lastTicks = ticks

        let storage = try? URL(filePath: "/").resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
        snapshot.storageFree = storage?.volumeAvailableCapacityForImportantUsage
        snapshot.storageTotal = storage?.volumeTotalCapacity.map(Int64.init)

        if let properties = registryProperties("AppleSmartBattery") {
            snapshot.battery = battery(from: properties, temperature: hottest(batteryKeys.map(smc_read)))
        }
        return snapshot
    }
}

/// Hottest plausible reading. Sensors on powered-down parts of the chip report zero or garbage.
func hottest(_ readings: [Double]) -> Double? {
    readings.filter { $0 > 5 && $0 < 130 }.max()
}

/// Busy share between two sets of user, system, idle and nice tick counters, which wrap around.
func load(from old: [UInt32], to new: [UInt32]) -> Double? {
    let deltas = zip(new, old).map { Double($0 &- $1) }
    let total = deltas.reduce(0, +)
    return total > 0 ? 1 - deltas[Int(CPU_STATE_IDLE)] / total : nil
}

func battery(from properties: [String: Any], temperature: Double?) -> Battery? {
    guard let charge = properties["CurrentCapacity"] as? Int else { return nil }
    // Newer Macs moved the capacity figures into a nested dictionary.
    let nested = properties["BatteryData"] as? [String: Any]
    func capacity(_ key: String) -> Int? { (properties[key] ?? nested?[key]) as? Int }

    let minutes = properties["TimeRemaining"] as? Int
    var health: Double?
    if let now = capacity("NominalChargeCapacity"), let new = capacity("DesignCapacity"), new > 0 {
        health = min(Double(now) / Double(new), 1)
    }
    return Battery(
        charge: charge,
        isPluggedIn: properties["ExternalConnected"] as? Bool ?? false,
        isCharging: properties["IsCharging"] as? Bool ?? false,
        // 65535 means macOS is still estimating.
        minutesLeft: minutes.flatMap { $0 > 0 && $0 < 65535 ? $0 : nil },
        cycles: properties["CycleCount"] as? Int,
        health: health,
        temperature: temperature)
}

private func select(_ prefix: String, from keys: [UInt32]) -> [UInt32] {
    keys.filter { String(decoding: withUnsafeBytes(of: $0.bigEndian, Array.init), as: UTF8.self).hasPrefix(prefix) }
}

private func value(_ key: String) -> Double? {
    let reading = smc_read(key.utf8.reduce(0) { $0 << 8 | UInt32($1) })
    return reading.isFinite ? reading : nil
}

private func registryProperties(_ className: String) -> [String: Any]? {
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(className))
    guard service != 0 else { return nil }
    defer { IOObjectRelease(service) }
    var properties: Unmanaged<CFMutableDictionary>?
    IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0)
    return properties?.takeRetainedValue() as? [String: Any]
}

private func readGPULoad() -> Double? {
    let statistics = registryProperties("IOAccelerator")?["PerformanceStatistics"] as? [String: Any]
    return (statistics?["Device Utilization %"] as? Double).map { $0 / 100 }
}

private func hostStatistics<T>(_ empty: T, _ fetch: (host_t, host_info_t, inout mach_msg_type_number_t) -> kern_return_t) -> T? {
    var statistics = empty
    var count = mach_msg_type_number_t(MemoryLayout<T>.size / MemoryLayout<integer_t>.size)
    let host = mach_host_self()
    defer { mach_port_deallocate(mach_task_self_, host) }
    let result = withUnsafeMutableBytes(of: &statistics) {
        fetch(host, $0.baseAddress!.assumingMemoryBound(to: integer_t.self), &count)
    }
    return result == KERN_SUCCESS ? statistics : nil
}

private func cpuTicks() -> [UInt32]? {
    hostStatistics(host_cpu_load_info()) { host_statistics($0, HOST_CPU_LOAD_INFO, $1, &$2) }
        .map { [$0.cpu_ticks.0, $0.cpu_ticks.1, $0.cpu_ticks.2, $0.cpu_ticks.3] }
}

/// App, wired and compressed memory, which is what Activity Monitor calls "Memory Used".
private func readMemoryUsed() -> Int64? {
    hostStatistics(vm_statistics64()) { host_statistics64($0, HOST_VM_INFO64, $1, &$2) }.map {
        let pages = Int64($0.internal_page_count) - Int64($0.purgeable_count)
            + Int64($0.wire_count) + Int64($0.compressor_page_count)
        return pages * Int64(getpagesize())
    }
}
