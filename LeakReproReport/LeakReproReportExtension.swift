import DeviceActivity
import SwiftUI

struct ReproReportSummary {
    let totalSeconds: TimeInterval
    let deviceCount: Int
    let appLines: [String]
    let renderedUTC: String
}

@main
struct LeakReproReportExtension: DeviceActivityReportExtension {
    var body: some DeviceActivityReportScene {
        ScopeReportScene(context: ReproConfig.currentDeviceContext)
        ScopeReportScene(context: ReproConfig.allDevicesContext)
    }
}

struct ScopeReportScene: DeviceActivityReportScene {
    let context: DeviceActivityReport.Context
    let content: (ReproReportSummary) -> ScopeReportView = { ScopeReportView(summary: $0) }

    func makeConfiguration(
        representing data: DeviceActivityResults<DeviceActivityData>
    ) async -> ReproReportSummary {
        var totalSeconds: TimeInterval = 0
        var deviceCount = 0
        var perApp: [String: TimeInterval] = [:]

        for await record in data {
            deviceCount += 1
            for await segment in record.activitySegments {
                for await category in segment.categories {
                    for await app in category.applications {
                        let secs = app.totalActivityDuration
                        guard secs > 0 else { continue }
                        totalSeconds += secs
                        let name = app.application.localizedDisplayName ?? app.application.bundleIdentifier ?? "App"
                        perApp[name, default: 0] += secs
                    }
                }
            }
        }

        let lines = perApp
            .sorted { $0.value > $1.value }
            .prefix(4)
            .map { "\($0.key): \(formatDuration($0.value))" }

        return ReproReportSummary(
            totalSeconds: totalSeconds,
            deviceCount: deviceCount,
            appLines: lines,
            renderedUTC: ReproTimestamp.utcNow()
        )
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded())
        return "\(total / 60)m \(total % 60)s"
    }
}

struct ScopeReportView: View {
    let summary: ReproReportSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(formattedTotal)
                .font(.system(.title3, design: .monospaced).bold())
            Text("devices: \(summary.deviceCount)")
                .font(.caption2)
                .foregroundStyle(.secondary)
            ForEach(summary.appLines, id: \.self) { line in
                Text(line)
                    .font(.system(.caption2, design: .monospaced))
                    .lineLimit(1)
            }
            Text("at \(summary.renderedUTC)")
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var formattedTotal: String {
        let total = Int(summary.totalSeconds.rounded())
        return "\(total / 60)m \(total % 60)s"
    }
}
