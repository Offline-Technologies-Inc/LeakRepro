import Combine
import DeviceActivity
import FamilyControls
import ManagedSettings
import SwiftUI
import UIKit

struct ContentView: View {
    @State private var authStatus: AuthorizationStatus = .notDetermined
    @State private var sharingEnabledDiagnostic: String = "reading..."
    @State private var selection = FamilyActivitySelection()
    @State private var showingPicker = false
    @State private var includesPastActivity = false
    @State private var activeEventsSummary = "none"
    @State private var logEntries: [String] = []
    @State private var utcClock = ReproTimestamp.utcNow()
    @State private var reportRefreshID = UUID()
    @State private var reportInterval = ContentView.fullDayInterval()
    @State private var statusBanner: String?

    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            List {
                clockAndDeviceSection
                controlsSection
                reportsSection
                logSection
            }
            .navigationTitle("LeakRepro")
            .navigationBarTitleDisplayMode(.inline)
            .familyActivityPicker(isPresented: $showingPicker, selection: $selection)
            .onAppear {
                refreshState()
            }
            .onReceive(tick) { now in
                utcClock = ReproTimestamp.utcNow(now)
                logEntries = ReproLogStore.readEntries()
            }
        }
    }

    private var clockAndDeviceSection: some View {
        Section("Device & UTC Clock") {
            Text(utcClock)
                .font(.system(.title3, design: .monospaced).bold())
                .frame(maxWidth: .infinity, alignment: .center)

            LabeledContent("Device", value: "\(UIDevice.current.model) · \(ProcessInfo.processInfo.operatingSystemVersionString)")
            LabeledContent("FamilyControls Auth", value: authLabel(authStatus))
            VStack(alignment: .leading, spacing: 2) {
                LabeledContent("sharingEnabled (SDK)", value: sharingEnabledDiagnostic)
                Text("Undocumented SDK property read off @MainActor; not proof of Settings toggle.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var controlsSection: some View {
        Section("Controls") {
            Button("1. Request Screen Time Access (.individual)") {
                Task { await requestAuthorization() }
            }

            Button("2. Pick Stock App (\(selection.applicationTokens.count) selected)") {
                showingPicker = true
            }

            Toggle("includesPastActivity", isOn: $includesPastActivity)

            HStack {
                Button("3. Start (1m, 2m, 5m)") {
                    startMonitoring()
                }
                .buttonStyle(.borderedProminent)
                .disabled(selection.applicationTokens.isEmpty)

                Button("Stop", role: .destructive) {
                    stopMonitoring()
                }
                .buttonStyle(.bordered)
            }

            LabeledContent("Armed Events", value: activeEventsSummary)

            if let statusBanner {
                Text(statusBanner)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var reportsSection: some View {
        Section {
            Button("Refresh Reports (tap right after t2)") {
                reportInterval = Self.fullDayInterval()
                reportRefreshID = UUID()
                ReproLogStore.append(source: "app", message: "Refreshed side-by-side DeviceActivityReport views")
            }
            .buttonStyle(.bordered)

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("devices: nil (Current)")
                        .font(.caption.bold())
                    DeviceActivityReport(
                        ReproConfig.currentDeviceContext,
                        filter: makeReportFilter(devices: nil)
                    )
                    .id("current-\(reportRefreshID.uuidString)")
                    .frame(minHeight: 110)
                }
                .frame(maxWidth: .infinity)
                .padding(6)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 4) {
                    Text("devices: .all (All)")
                        .font(.caption.bold())
                    DeviceActivityReport(
                        ReproConfig.allDevicesContext,
                        filter: makeReportFilter(devices: .all)
                    )
                    .id("all-\(reportRefreshID.uuidString)")
                    .frame(minHeight: 110)
                }
                .frame(maxWidth: .infinity)
                .padding(6)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
            }
        } header: {
            Text("DeviceActivityReport Split (Visual Capture)")
        } footer: {
            Text("Explicit full-day .daily filter. Report extension sandbox cannot write to App Group.")
        }
    }

    private var logSection: some View {
        Section {
            HStack {
                Button("Copy Log") {
                    UIPasteboard.general.string = logEntries.joined(separator: "\n")
                    statusBanner = "Copied \(logEntries.count) log lines"
                }
                Spacer()
                Button("Clear Log", role: .destructive) {
                    ReproLogStore.clear()
                    logEntries = []
                    statusBanner = "Log cleared"
                }
            }

            if logEntries.isEmpty {
                Text("No events logged yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(logEntries.reversed().enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(.caption2, design: .monospaced))
                        .textSelection(.enabled)
                }
            }
        } header: {
            Text("Live UTC Fire Log (\(logEntries.count))")
        }
    }

    private func makeReportFilter(devices: DeviceActivityFilter.Devices?) -> DeviceActivityFilter {
        DeviceActivityFilter(
            segment: .daily(during: reportInterval),
            devices: devices,
            applications: selection.applicationTokens
        )
    }

    private static func fullDayInterval(now: Date = Date()) -> DateInterval {
        let cal = Calendar.current
        let start = cal.startOfDay(for: now)
        let end = cal.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        return DateInterval(start: start, end: end)
    }

    private func refreshState() {
        authStatus = AuthorizationCenter.shared.authorizationStatus
        logEntries = ReproLogStore.readEntries()

        Task.detached(priority: .utility) {
            let sharing = DeviceActivityAuthorization.sharingEnabled
            let center = DeviceActivityCenter()
            let events = center.events(for: ReproConfig.activityName)
            let names = events.keys.map(\.rawValue).sorted().joined(separator: ", ")

            await MainActor.run {
                sharingEnabledDiagnostic = sharing ? "true" : "false"
                activeEventsSummary = names.isEmpty ? "none" : names
            }
        }
    }

    private func requestAuthorization() async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            authStatus = AuthorizationCenter.shared.authorizationStatus
            ReproLogStore.append(source: "app", message: "Authorization granted (\(authLabel(authStatus)))")
            refreshState()
        } catch {
            statusBanner = "Auth error: \(error.localizedDescription)"
            ReproLogStore.append(source: "app", message: "Authorization failed: \(error.localizedDescription)")
        }
    }

    private func startMonitoring() {
        let tokens = selection.applicationTokens
        let past = includesPastActivity
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString

        Task.detached(priority: .userInitiated) {
            let center = DeviceActivityCenter()
            center.stopMonitoring([ReproConfig.activityName])

            let schedule = DeviceActivitySchedule(
                intervalStart: DateComponents(hour: 0, minute: 0),
                intervalEnd: DateComponents(hour: 23, minute: 59),
                repeats: true
            )

            var events: [DeviceActivityEvent.Name: DeviceActivityEvent] = [:]
            for minutes in ReproConfig.thresholdMinutes {
                let name = ReproConfig.eventName(forMinutes: minutes)
                events[name] = DeviceActivityEvent(
                    applications: tokens,
                    threshold: DateComponents(minute: minutes),
                    includesPastActivity: past
                )
            }

            let sharing = DeviceActivityAuthorization.sharingEnabled
            do {
                try center.startMonitoring(ReproConfig.activityName, during: schedule, events: events)
                ReproLogStore.append(
                    source: "app",
                    message: "Armed \(tokens.count) app(s) [1m, 2m, 5m sentinel] includesPastActivity=\(past) sharingEnabled(diag)=\(sharing) OS=\(osVersion)"
                )
                await MainActor.run {
                    statusBanner = "Monitoring started"
                    reportInterval = Self.fullDayInterval()
                    reportRefreshID = UUID()
                    refreshState()
                }
            } catch {
                ReproLogStore.append(source: "app", message: "startMonitoring error: \(error.localizedDescription)")
                await MainActor.run {
                    statusBanner = "Monitor error: \(error.localizedDescription)"
                }
            }
        }
    }

    private func stopMonitoring() {
        Task.detached(priority: .userInitiated) {
            DeviceActivityCenter().stopMonitoring([ReproConfig.activityName])
            ReproLogStore.append(source: "app", message: "Stopped monitoring")
            await MainActor.run {
                statusBanner = "Monitoring stopped"
                refreshState()
            }
        }
    }

    private func authLabel(_ status: AuthorizationStatus) -> String {
        switch status {
        case .notDetermined: return "notDetermined"
        case .denied: return "denied"
        case .approved: return "approved"
        @unknown default: return "unknown"
        }
    }
}
