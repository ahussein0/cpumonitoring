import SwiftUI

struct ProcessRowView: View {
    let app: AggregatedAppInfo
    var onTerminate: (() -> Void)?

    @State private var isHovering = false

    private var cpuColor: Color {
        CPUThresholds.color(for: app.cpuPercentage)
    }

    var body: some View {
        HStack(spacing: 12) {
            // App icon
            appIconView

            // App name and process count
            VStack(alignment: .leading, spacing: 2) {
                Text(app.displayName)
                    .font(.system(size: 13))
                    .lineLimit(1)

                if app.processCount > 1 {
                    Text("\(app.processCount) processes")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            // CPU percentage and bar
            VStack(alignment: .trailing, spacing: 4) {
                Text(app.formattedCPU)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundColor(cpuColor)
                    .frame(width: 60, alignment: .trailing)

                cpuBar
            }

            // Kill button (visible on hover)
            if let onTerminate {
                Button(action: onTerminate) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.red.opacity(isHovering ? 1.0 : 0.0))
                }
                .buttonStyle(.plain)
                .help("Quit \(app.displayName)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .onHover { hovering in
            isHovering = hovering
        }
    }

    @ViewBuilder
    private var appIconView: some View {
        if let icon = app.icon {
            Image(nsImage: icon)
                .resizable()
                .frame(
                    width: AppDefaults.iconSize,
                    height: AppDefaults.iconSize
                )
        } else {
            Image(systemName: "app.fill")
                .resizable()
                .frame(
                    width: AppDefaults.iconSize,
                    height: AppDefaults.iconSize
                )
                .foregroundStyle(.secondary)
        }
    }

    private var cpuBar: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.secondary.opacity(0.2))

                RoundedRectangle(cornerRadius: 2)
                    .fill(cpuColor)
                    .frame(
                        width: geometry.size.width * barFillRatio
                    )
            }
        }
        .frame(width: 60, height: 4)
    }

    /// Map CPU percentage to a 0...1 fill ratio.
    /// Uses 100% as the visual max (even though actual can exceed on multi-core).
    private var barFillRatio: CGFloat {
        CGFloat(min(app.cpuPercentage / 100.0, 1.0))
    }
}
