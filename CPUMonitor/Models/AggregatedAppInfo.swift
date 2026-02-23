import AppKit

struct AggregatedAppInfo: Identifiable {
    let id: String
    let displayName: String
    let cpuPercentage: Double
    let processCount: Int
    let icon: NSImage?
    let mainProcessPath: String
    let pids: [pid_t]

    var formattedCPU: String {
        String(format: "%.1f%%", cpuPercentage)
    }
}
