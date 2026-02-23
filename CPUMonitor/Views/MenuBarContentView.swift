import SwiftUI

struct MenuBarContentView: View {
    @Bindable var monitor: ProcessMonitor

    var body: some View {
        VStack(spacing: 0) {
            HeaderView(
                systemCPU: monitor.systemCPUPercentage,
                refreshInterval: monitor.settings.refreshInterval,
                onRefreshIntervalChange: { newInterval in
                    monitor.updateRefreshInterval(newInterval)
                }
            )

            Divider()

            processListSection

            Divider()

            footerSection
        }
        .frame(width: AppDefaults.popoverWidth)
        .onAppear {
            if !monitor.isMonitoring {
                monitor.startSystemMonitoring()
            }
            monitor.startProcessMonitoring()
        }
        .onDisappear {
            monitor.stopProcessMonitoring()
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private var processListSection: some View {
        if monitor.aggregatedApps.isEmpty {
            ContentUnavailableView(
                "No Active Processes",
                systemImage: "cpu",
                description: Text("Waiting for CPU activity data...")
            )
            .frame(height: AppDefaults.processListHeight)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(monitor.aggregatedApps) { app in
                        ProcessRowView(app: app, onTerminate: {
                            monitor.terminateApp(app.id)
                        })
                        if app.id != monitor.aggregatedApps.last?.id {
                            Divider()
                                .padding(.leading, 56)
                        }
                    }
                }
            }
            .frame(height: AppDefaults.processListHeight)
        }
    }

    private var footerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Updated \(monitor.lastUpdateTime, style: .relative) ago")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let error = monitor.errorMessage {
                    Text(error)
                        .font(.caption2)
                        .foregroundStyle(.red)
                        .lineLimit(1)
                }
            }

            Spacer()

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(8)
    }
}
