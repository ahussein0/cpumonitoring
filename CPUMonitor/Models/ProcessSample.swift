import Foundation

struct CPUSample {
    let timestamp: TimeInterval
    let userTime: UInt64
    let systemTime: UInt64
    let pid: pid_t
}

struct AppProcessInfo: Identifiable {
    let id: pid_t
    let pid: pid_t
    let name: String
    let executablePath: String
    let cpuPercentage: Double
    let bundleIdentifier: String?
}
