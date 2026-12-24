import Foundation
import Testing
@testable import Vitals

@Test func loadIsBusyShareOfElapsedTicks() {
    #expect(load(from: [0, 0, 0, 0], to: [20, 5, 75, 0]) == 0.25)
    #expect(load(from: [1, 1, 1, 1], to: [1, 1, 1, 1]) == nil)
}

@Test func loadSurvivesCounterWraparound() {
    #expect(load(from: [.max - 9, 0, 0, 0], to: [40, 0, 50, 0]) == 0.5)
}

@Test func hottestIgnoresImplausibleSensors() {
    #expect(hottest([0, 41, 52, -9199, 300, .nan]) == 52)
    #expect(hottest([0, .nan]) == nil)
}

@Test func batteryReadsNestedCapacityAndIgnoresPendingEstimate() {
    let result = battery(from: [
        "CurrentCapacity": 80, "IsCharging": true, "ExternalConnected": true, "TimeRemaining": 65535, "CycleCount": 92,
        "BatteryData": ["NominalChargeCapacity": 4000, "DesignCapacity": 5000],
    ], temperature: 24)
    #expect(result == Battery(charge: 80, isPluggedIn: true, isCharging: true, minutesLeft: nil, cycles: 92, health: 0.8, temperature: 24))
    #expect(battery(from: [:], temperature: nil) == nil)
}

@Test func statusText() {
    var battery = Battery(charge: 80, isPluggedIn: false, isCharging: false, minutesLeft: 558)
    // The unit names depend on the system language.
    #expect(status(of: battery).wholeMatch(of: /80%, 9\D+18\D+ left/) != nil)
    battery.isPluggedIn = true
    #expect(status(of: battery) == "80%, plugged in")
    battery.isCharging = true
    battery.minutesLeft = nil
    #expect(status(of: battery) == "80%, charging")
    #expect(fanSpeeds([0, 0]) == "Off")
    #expect(fanSpeeds([1350, 0]) == "\(1350.formatted()) / 0 rpm")
}

/// Reads this Mac's real sensors, so it fails if a chip or macOS update changes them.
@Test func liveSensorsReport() async throws {
    let sensors = await Sensors()
    try await Task.sleep(for: .seconds(1))
    let snapshot = await sensors.read()
    #expect(snapshot.cpuTemperature != nil)
    #expect(snapshot.gpuTemperature != nil)
    #expect(try #require(snapshot.watts) > 0)
    #expect((0...1).contains(try #require(snapshot.cpuLoad)))
    #expect((0...1).contains(try #require(snapshot.gpuLoad)))
    #expect((1...Int64(ProcessInfo.processInfo.physicalMemory)).contains(try #require(snapshot.memoryUsed)))
}
