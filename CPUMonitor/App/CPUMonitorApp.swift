import SwiftUI

@main
struct CPUMonitorApp: App {
    @State private var monitor = ProcessMonitor()

    var body: some Scene {
        MenuBarExtra {
            MenuBarContentView(monitor: monitor)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "cpu")
                Text(String(format: "%.0f%%", monitor.systemCPUPercentage))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
            }
        }
        .menuBarExtraStyle(.window)
    }
}
