import SwiftUI

enum CPUThresholds {
    static let low: Double = 10.0
    static let medium: Double = 30.0
    static let high: Double = 60.0

    static func color(for percentage: Double) -> Color {
        switch percentage {
        case ..<low:
            return .green
        case low..<medium:
            return .yellow
        case medium..<high:
            return .orange
        default:
            return .red
        }
    }
}

enum AppDefaults {
    static let refreshInterval: TimeInterval = 2.0
    static let topProcessCount: Int = 10
    static let minimumCPUThreshold: Double = 0.5
    static let popoverWidth: CGFloat = 350
    static let processListHeight: CGFloat = 300
    static let iconSize: CGFloat = 32
}
