import SwiftUI

/// Environment-backed integration shell shared by Home and Profile. The reusable
/// management views stay callback-driven while this host performs AlarmKit + durable
/// store mutations and keeps scheduling errors visible inside the presented sheet.
struct WakeAlarmManagementHost: View {
    @EnvironmentObject private var wakeAlarms: WakeAlarmStore
    @EnvironmentObject private var coordinator: WakeAlarmCoordinator

    @StateObject private var previewPlayer = AlarmPlayer()
    @StateObject private var cameraPreflight = ObjectHuntCameraService()
    @State private var errorMessage: String?

    let showsDismissButton: Bool

    init(showsDismissButton: Bool = true) {
        self.showsDismissButton = showsDismissButton
    }

    var body: some View {
        WakeAlarmManagementView(
            alarms: wakeAlarms.alarms,
            showsDismissButton: showsDismissButton,
            onSave: save,
            onSetEnabled: setEnabled,
            onDelete: delete,
            onPreviewSound: { previewPlayer.preview(sound: $0) }
        )
        .alert(
            "Alarm update failed",
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "Please try again.")
        }
        .onDisappear {
            previewPlayer.stop()
        }
    }

    private func save(_ alarm: WakeAlarm) {
        Task {
            let previousAlarm = wakeAlarms.alarm(withID: alarm.id)
            var didPersistAttemptedAlarm = false
            do {
                try await prepareObjectHuntCameraIfNeeded(for: alarm)
                if previousAlarm == nil {
                    try wakeAlarms.add(alarm)
                } else {
                    try wakeAlarms.update(alarm)
                }
                didPersistAttemptedAlarm = true
                // The durable domain is the source of truth. If the process exits
                // before AlarmKit finishes, launch/foreground reconciliation reapplies
                // this exact configuration using the same stable identifier.
                try await coordinator.apply(alarm)
                AnalyticsService.shared.trackAlarmSet(
                    alarm: alarm,
                    previousAlarm: previousAlarm
                )
            } catch {
                if didPersistAttemptedAlarm {
                    await restoreAlarmAfterFailedApply(
                        attemptedAlarm: alarm,
                        previousAlarm: previousAlarm
                    )
                }
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Keep the management UI honest when AlarmKit rejects a mutation. A failed
    /// enable must not remain visibly on when no matching system alarm exists.
    private func restoreAlarmAfterFailedApply(
        attemptedAlarm: WakeAlarm,
        previousAlarm: WakeAlarm?
    ) async {
        do {
            if let previousAlarm {
                try wakeAlarms.update(previousAlarm)
                try? await coordinator.apply(previousAlarm)
            } else {
                _ = try wakeAlarms.remove(id: attemptedAlarm.id)
                try? await coordinator.removeSystemAlarm(id: attemptedAlarm.id)
            }
        } catch {
            // Preserve the original scheduling error for the user. Foreground
            // reconciliation can retry a rare persistence rollback failure.
        }
    }

    private func prepareObjectHuntCameraIfNeeded(for alarm: WakeAlarm) async throws {
        guard alarm.isEnabled else { return }
        switch alarm.wakeMission {
        case .objectHunt, .makeBed, .handstand, .pool:
            break
        }

        var state = cameraPreflight.preflight()
        if state == .needsPermission {
            await cameraPreflight.requestPermission()
            state = cameraPreflight.preflight()
        }

        switch state {
        case .ready:
            return
        case .denied:
            throw WakeAlarmSetupError.cameraDenied
        case .restricted:
            throw WakeAlarmSetupError.cameraRestricted
        case .unavailable(let message):
            throw WakeAlarmSetupError.cameraUnavailable(message)
        case .idle, .checking, .needsPermission, .requestingPermission:
            throw WakeAlarmSetupError.cameraNotReady
        }
    }

    private func setEnabled(_ id: AlarmID, _ isEnabled: Bool) {
        guard var alarm = wakeAlarms.alarm(withID: id) else { return }
        alarm.isEnabled = isEnabled
        save(alarm)
    }

    private func delete(_ id: AlarmID) {
        Task {
            do {
                try wakeAlarms.remove(id: id)
                try await coordinator.removeSystemAlarm(id: id)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

private enum WakeAlarmSetupError: LocalizedError {
    case cameraDenied
    case cameraRestricted
    case cameraUnavailable(String)
    case cameraNotReady

    var errorDescription: String? {
        switch self {
        case .cameraDenied:
            "Camera access is off. Enable Camera for Koala in Settings before turning on a camera-based Morning Quest."
        case .cameraRestricted:
            "Camera access is restricted on this iPhone, so camera-based Morning Quests cannot be enabled."
        case .cameraUnavailable(let message):
            message
        case .cameraNotReady:
            "The camera is not ready yet. Please try enabling the alarm again."
        }
    }
}
