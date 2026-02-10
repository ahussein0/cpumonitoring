import Foundation

struct MonitorSettings {
    var refreshInterval: TimeInterval = AppDefaults.refreshInterval
    var topProcessCount: Int = AppDefaults.topProcessCount
    var minimumCPUThreshold: Double = AppDefaults.minimumCPUThreshold

    static let refreshIntervalOptions: [TimeInterval] = [1.0, 2.0, 5.0]
    static let topCountOptions: [Int] = [5, 10, 15, 20]
}
