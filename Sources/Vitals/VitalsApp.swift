import SwiftUI

@main
struct Vitals {
    @MainActor static func main() {
        let delegate = AppDelegate()
        NSApplication.shared.delegate = delegate
        withExtendedLifetime(delegate) { NSApplication.shared.run() }
    }
}

// AppKit rather than MenuBarExtra, whose panel does not open from an accessibility press.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let panel = NSHostingController(rootView: Panel(snapshot: Snapshot(), thermalState: .nominal))
    private var closedAt = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel.sizingOptions = .preferredContentSize
        popover.contentViewController = panel
        popover.behavior = .transient
        popover.delegate = self

        let button = item.button!
        button.image = NSImage(systemSymbolName: "thermometer.medium", accessibilityDescription: nil)
        button.imagePosition = .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: NSFont.menuBarFont(ofSize: 0).pointSize, weight: .regular)
        button.target = self
        button.action = #selector(togglePanel)
        button.sendAction(on: .leftMouseDown)

        Task {
            let sensors = await Sensors()
            while true {
                show(await sensors.read())
                try await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func show(_ snapshot: Snapshot) {
        let temperature = snapshot.cpuTemperature.map(degrees) ?? "–"
        item.button?.title = temperature
        item.button?.setAccessibilityLabel("CPU temperature \(temperature)")
        panel.rootView = Panel(snapshot: snapshot, thermalState: ProcessInfo.processInfo.thermalState)
    }

    @objc private func togglePanel(_ button: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(nil)
        } else if Date.now.timeIntervalSince(closedAt) > 0.3 {
            // A click on the item dismisses the popover first, and must not reopen it.
            NSApp.activate()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func popoverWillClose(_ notification: Notification) { closedAt = .now }
}
