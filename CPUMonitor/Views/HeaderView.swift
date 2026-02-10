import SwiftUI

struct HeaderView: View {
    let systemCPU: Double
    let refreshInterval: TimeInterval
    let onRefreshIntervalChange: (TimeInterval) -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "cpu")
                    .font(.title2)
                    .foregroundStyle(CPUThresholds.color(for: systemCPU))

                VStack(alignment: .leading, spacing: 2) {
                    Text("System CPU")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(String(format: "%.1f%%", systemCPU))
                        .font(.title2)
                        .fontWeight(.semibold)
                        .contentTransition(.numericText())
                }

                Spacer()

                Picker("Refresh", selection: Binding(
                    get: { refreshInterval },
                    set: { onRefreshIntervalChange($0) }
                )) {
                    ForEach(MonitorSettings.refreshIntervalOptions, id: \.self) { interval in
                        Text("\(Int(interval))s").tag(interval)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
            }

            ProgressView(value: min(systemCPU, 100), total: 100)
                .tint(CPUThresholds.color(for: systemCPU))
        }
        .padding()
    }
}
