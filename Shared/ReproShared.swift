import DeviceActivity
import Foundation
import OSLog
import SwiftUI

enum ReproConfig {
    static let appGroupID = "group.com.okee.leakrepro"
    static let activityName = DeviceActivityName("leakReproDaily")
    static let logDefaultsKey = "repro.utcFireLog"
    static let thresholdMinutes = [1, 2, 5]

    static let currentDeviceContext = DeviceActivityReport.Context("leakrepro.currentDevice")
    static let allDevicesContext = DeviceActivityReport.Context("leakrepro.allDevices")

    static func eventName(forMinutes minutes: Int) -> DeviceActivityEvent.Name {
        if minutes == 5 {
            return DeviceActivityEvent.Name("threshold_5m_sentinel")
        }
        return DeviceActivityEvent.Name("threshold_\(minutes)m")
    }
}

enum ReproTimestamp {
    static func utcNow(_ date: Date = Date()) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter.string(from: date)
    }
}

enum ReproLogStore {
    private static let logger = Logger(subsystem: "com.okee.leakrepro", category: "log")
    private static let maxEntries = 200

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: ReproConfig.appGroupID)
    }

    static func append(source: String, message: String, at date: Date = Date()) {
        let stamp = ReproTimestamp.utcNow(date)
        let line = "[\(stamp)] [\(source)] \(message)"
        logger.notice("\(line, privacy: .public)")

        guard let defaults else { return }
        var entries = defaults.stringArray(forKey: ReproConfig.logDefaultsKey) ?? []
        entries.append(line)
        if entries.count > maxEntries {
            entries.removeFirst(entries.count - maxEntries)
        }
        defaults.set(entries, forKey: ReproConfig.logDefaultsKey)
    }

    static func readEntries() -> [String] {
        defaults?.stringArray(forKey: ReproConfig.logDefaultsKey) ?? []
    }

    static func clear() {
        defaults?.removeObject(forKey: ReproConfig.logDefaultsKey)
    }
}
