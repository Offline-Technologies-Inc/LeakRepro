# LeakRepro

Minimal standalone iOS reproducer for Apple Screen Time bug **FB15103784** (Apple Developer Forums [thread 763542](https://developer.apple.com/forums/thread/763542)): `DeviceActivityMonitor.eventDidReachThreshold` fires on an idle iPhone from app usage on another device on the same Apple Account, even when **Share Across Devices** is OFF on every device.

## What is inside

Three tiny targets, zero third-party packages, zero networking:

- `LeakRepro`: Host SwiftUI app with a live UTC clock, `.individual` `FamilyControls` authorization, `FamilyActivityPicker`, `includesPastActivity` toggle, Start/Stop/Clear controls, live App Group UTC fire log, off-`@MainActor` diagnostic `DeviceActivityAuthorization.sharingEnabled` readout, and side-by-side `DeviceActivityReport` views (`devices: nil` vs `devices: .all`) with an explicit **Refresh Reports** button.
- `LeakReproMonitor`: `DeviceActivityMonitor` extension logging `intervalDidStart`, `intervalDidEnd`, `eventDidReachThreshold`, and `eventWillReachThresholdWarning` with UTC timestamps to the shared App Group and unified logs (`subsystem: "com.okee.leakrepro"`).
- `LeakReproReport`: Minimal `DeviceActivityReportExtension` rendering full-day `.daily` totals for `devices: nil` (current device) and `devices: .all` (visual capture only; report extension sandboxing prevents App Group writes).

## Requirements and signing

- A **paid Apple Developer Program team** (free Personal Teams cannot provision `com.apple.developer.family-controls` on device).
- Use **Development cable signing** only via Xcode (zero Apple entitlement approval needed). Do not build for TestFlight or Ad Hoc, which requires 3 separate Apple Family Controls distribution approvals.
- If building under a different team, update `DEVELOPMENT_TEAM`, all 3 bundle IDs (`com.okee.leakrepro*`), and the App Group ID (`group.com.okee.leakrepro`) in `project.yml`, the 3 `.entitlements` files, and `Shared/ReproShared.swift`, then run `xcodegen generate`.

## Repro protocol (10-minute test)

1. Verify **Share Across Devices** is OFF on every device signed into the Apple Account.
2. Cable-install `LeakRepro` onto idle **Device B** (and active **Device A** if both are iPhones).
3. On Device B (and Device A if iOS), grant Screen Time access, pick one untouched stock app with 0m daily usage (`Calculator`, `Compass`, `Tips`, `Translate`, or `Voice Memos`), and tap **Start Monitoring** (`1m`, `2m`, plus `5m` sentinel on `00:00` to `23:59`).
4. Leave Device B idle on `LeakRepro`. On Device A (Auto-Lock set to Never), open the picked stock app at `t0` and keep it active for **2 minutes 15 seconds**.
5. Stop using Device A and watch Device B's UTC fire log.
   - If idle Device B fires `threshold_1m` or `threshold_2m` (`t2`), stop immediately, tap **Refresh Reports**, screenshot/record both `DeviceActivityReport` cards, and trigger `sysdiagnose` on both devices.
   - Wait a full **10 minutes** after stopping Device A before marking any trial clean (leaks with Share Across Devices OFF can arrive up to ~6 minutes late).
6. Inspect Device B's `sysdiagnose` unified logs in the 10 seconds before `t2`:
   ```bash
   log show --info --debug <DeviceB.logarchive> \
     --start "<t2 - 10s>" --end "<t2 + 5s>" \
     --predicate 'process IN {"UsageTrackingAgent", "ScreenTimeAgent", "biomed", "coreduetd"} OR subsystem == "com.okee.leakrepro"'
   ```
