import SwiftUI

struct Panel: View {
    let snapshot: Snapshot
    let thermalState: ProcessInfo.ThermalState

    var body: some View {
        VStack(spacing: 10) {
            header
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    Tile("CPU", symbol: "cpu", value: snapshot.cpuTemperature.map(degrees),
                         detail: snapshot.cpuLoad.map { "\(percent($0)) load" }, fraction: snapshot.cpuLoad)
                    Tile("GPU", symbol: "square.3.layers.3d", value: snapshot.gpuTemperature.map(degrees),
                         detail: snapshot.gpuLoad.map { "\(percent($0)) load" }, fraction: snapshot.gpuLoad)
                }
                GridRow {
                    Tile("Memory", symbol: "memorychip", value: snapshot.memoryUsed.map { bytes($0, .memory) },
                         detail: "used of \(bytes(memoryTotal, .memory))",
                         fraction: snapshot.memoryUsed.map { Double($0) / Double(memoryTotal) })
                    Tile("Storage", symbol: "internaldrive", value: snapshot.storageFree.map { bytes($0, .file) },
                         detail: snapshot.storageTotal.map { "free of \(bytes($0, .file))" }, fraction: storageUsed)
                }
            }
            details
            HStack {
                Spacer()
                Button("Quit Vitals") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
                    .buttonStyle(.borderless)
            }
        }
        .padding(14)
        .frame(width: 320)
    }

    private var header: some View {
        HStack {
            Text(chipName).font(.headline)
            Spacer()
            Label(thermalState.title, systemImage: thermalState.symbol)
                .font(.subheadline)
                .symbolRenderingMode(.multicolor)
                .help("Heat status reported by macOS")
        }
    }

    private var details: some View {
        VStack(spacing: 8) {
            if let watts = snapshot.watts {
                Row("System power", symbol: "bolt", value: "\(watts.formatted(.number.precision(.fractionLength(1)))) W")
            }
            if !snapshot.fans.isEmpty {
                Row(snapshot.fans.count == 1 ? "Fan" : "Fans", symbol: "fan", value: fanSpeeds(snapshot.fans))
            }
            if let temperature = snapshot.ssdTemperature {
                Row("SSD temperature", symbol: "internaldrive", value: degrees(temperature))
            }
            if let battery = snapshot.battery {
                Divider()
                Row("Battery", symbol: battery.isPluggedIn ? "battery.100percent.bolt" : "battery.75percent", value: status(of: battery))
                if let temperature = battery.temperature {
                    Row("Battery temperature", symbol: "thermometer.medium", value: degrees(temperature))
                }
                if let health = battery.health {
                    Row("Battery health", symbol: "heart",
                        value: percent(health) + (battery.cycles.map { ", \($0) cycles" } ?? ""))
                }
            }
        }
        .modifier(Card())
    }

    private var storageUsed: Double? {
        guard let free = snapshot.storageFree, let total = snapshot.storageTotal, total > 0 else { return nil }
        return 1 - Double(free) / Double(total)
    }
}

private struct Tile: View {
    let title: String, symbol: String, value: String?, detail: String?, fraction: Double?

    init(_ title: String, symbol: String, value: String?, detail: String?, fraction: Double?) {
        (self.title, self.symbol, self.value, self.detail, self.fraction) = (title, symbol, value, detail, fraction)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            Text(value ?? "–")
                .font(.system(.title, design: .rounded, weight: .semibold))
                .monospacedDigit()
            Gauge(value: min(max(fraction ?? 0, 0), 1)) { EmptyView() }
                .gaugeStyle(.accessoryLinearCapacity)
                .tint(.accentColor)
                .accessibilityHidden(true)
            Text(detail ?? "Unavailable")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .modifier(Card())
        .accessibilityElement(children: .combine)
    }
}

private struct Row: View {
    let title: String, symbol: String, value: String

    init(_ title: String, symbol: String, value: String) {
        (self.title, self.symbol, self.value) = (title, symbol, value)
    }

    var body: some View {
        HStack {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 20)
            Text(title)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct Card: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(.quinary, in: .rect(cornerRadius: 14, style: .continuous))
    }
}

private let memoryTotal = Int64(ProcessInfo.processInfo.physicalMemory)

private let chipName: String = {
    var size = 0
    sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
    var buffer = [UInt8](repeating: 0, count: size)
    sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0)
    return String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
}()

func degrees(_ celsius: Double) -> String { "\(Int(celsius.rounded()))°" }

func percent(_ fraction: Double) -> String { fraction.formatted(.percent.precision(.fractionLength(0))) }

private func bytes(_ count: Int64, _ style: ByteCountFormatStyle.Style) -> String { count.formatted(.byteCount(style: style)) }

func fanSpeeds(_ fans: [Double]) -> String {
    if fans.allSatisfy({ $0 < 1 }) { return "Off" }
    return fans.map { Int($0.rounded()).formatted() }.joined(separator: " / ") + " rpm"
}

func status(of battery: Battery) -> String {
    let charge = "\(battery.charge)%"
    let time = battery.minutesLeft.map { Duration.seconds($0 * 60).formatted(.units(allowed: [.hours, .minutes], width: .narrow)) }
    if battery.isCharging { return charge + (time.map { ", \($0) to full" } ?? ", charging") }
    if battery.isPluggedIn { return "\(charge), plugged in" }
    return charge + (time.map { ", \($0) left" } ?? "")
}

private extension ProcessInfo.ThermalState {
    var title: String {
        switch self {
        case .nominal: "Normal"
        case .fair: "Warm"
        case .serious: "Hot"
        case .critical: "Critical"
        @unknown default: "Unknown"
        }
    }

    var symbol: String {
        switch self {
        case .nominal: "checkmark.circle.fill"
        case .fair: "thermometer.medium"
        case .serious, .critical: "exclamationmark.triangle.fill"
        @unknown default: "questionmark.circle"
        }
    }
}
