import DeviceActivity
import Foundation

class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        ReproLogStore.append(
            source: "monitor",
            message: "intervalDidStart activity=\(activity.rawValue) OS=\(ProcessInfo.processInfo.operatingSystemVersionString)"
        )
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        ReproLogStore.append(
            source: "monitor",
            message: "intervalDidEnd activity=\(activity.rawValue)"
        )
    }

    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)
        let sharing = DeviceActivityAuthorization.sharingEnabled
        ReproLogStore.append(
            source: "monitor",
            message: "FIRED event=\(event.rawValue) activity=\(activity.rawValue) sharingEnabled(diag)=\(sharing)"
        )
    }

    override func eventWillReachThresholdWarning(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventWillReachThresholdWarning(event, activity: activity)
        ReproLogStore.append(
            source: "monitor",
            message: "WARNING event=\(event.rawValue) activity=\(activity.rawValue)"
        )
    }
}
