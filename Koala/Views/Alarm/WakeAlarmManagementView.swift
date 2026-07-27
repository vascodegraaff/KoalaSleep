import SwiftUI

/// Multiple-alarm management surface. Persistence and AlarmKit work are deliberately
/// delegated to callbacks so this view remains reusable and easy to preview.
struct WakeAlarmManagementView: View {
    @Environment(\.dismiss) private var dismiss

    let alarms: [WakeAlarm]
    let showsDismissButton: Bool
    let onSave: (WakeAlarm) -> Void
    let onSetEnabled: (AlarmID, Bool) -> Void
    let onDelete: (AlarmID) -> Void
    let onPreviewSound: (AlarmSound) -> Void

    @State private var editorSheet: WakeAlarmEditorSheet?
    @State private var pendingDeletion: WakeAlarm?

    init(
        alarms: [WakeAlarm],
        showsDismissButton: Bool = true,
        onSave: @escaping (WakeAlarm) -> Void,
        onSetEnabled: @escaping (AlarmID, Bool) -> Void,
        onDelete: @escaping (AlarmID) -> Void,
        onPreviewSound: @escaping (AlarmSound) -> Void = { _ in }
    ) {
        self.alarms = alarms
        self.showsDismissButton = showsDismissButton
        self.onSave = onSave
        self.onSetEnabled = onSetEnabled
        self.onDelete = onDelete
        self.onPreviewSound = onPreviewSound
    }

    var body: some View {
        NavigationStack {
            ZStack {
                KoalaTheme.appCanvas
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        introduction

                        if sortedAlarms.isEmpty {
                            emptyState
                        } else {
                            ForEach(sortedAlarms) { alarm in
                                WakeAlarmManagementRow(
                                    alarm: alarm,
                                    onEdit: {
                                        editorSheet = WakeAlarmEditorSheet(alarm: alarm)
                                    },
                                    onSetEnabled: { isEnabled in
                                        onSetEnabled(alarm.id, isEnabled)
                                    },
                                    onRequestDelete: {
                                        pendingDeletion = alarm
                                    }
                                )
                            }
                        }

                        noSnoozeNotice
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .padding(.bottom, 36)
                }
            }
            .navigationTitle("Wake-up alarms")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(KoalaTheme.appCanvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbar {
                if showsDismissButton {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                            .font(KoalaTypography.style(.body, weight: .semibold))
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        editorSheet = WakeAlarmEditorSheet(alarm: nil)
                    } label: {
                        Image(systemName: "plus")
                            .font(KoalaTypography.symbol(size: 17, weight: .bold))
                    }
                    .accessibilityLabel("Add alarm")
                }
            }
        }
        .sheet(item: $editorSheet) { sheet in
            WakeAlarmEditorView(
                alarm: sheet.alarm,
                onSave: onSave,
                onPreviewSound: onPreviewSound
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .alert(
            "Delete alarm?",
            isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { isPresented in
                    if !isPresented { pendingDeletion = nil }
                }
            )
        ) {
            Button("Cancel", role: .cancel) {
                pendingDeletion = nil
            }
            Button("Delete", role: .destructive) {
                guard let pendingDeletion else { return }
                onDelete(pendingDeletion.id)
                self.pendingDeletion = nil
            }
        } message: {
            Text("This removes the alarm and its schedule from this iPhone.")
        }
    }

    private var sortedAlarms: [WakeAlarm] {
        let now = Date()
        return alarms.sorted { left, right in
            if left.isEnabled != right.isEnabled {
                return left.isEnabled && !right.isEnabled
            }

            let leftDate = WakeAlarmPresentation.nextOccurrence(for: left, after: now)
            let rightDate = WakeAlarmPresentation.nextOccurrence(for: right, after: now)

            switch (leftDate, rightDate) {
            case let (leftDate?, rightDate?):
                return leftDate < rightDate
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return left.label.localizedCaseInsensitiveCompare(right.label) == .orderedAscending
            }
        }
    }

    private var introduction: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "sunrise.fill")
                .font(KoalaTypography.system(size: 20, weight: .heavy))
                .foregroundStyle(KoalaTheme.amber)
                .frame(width: 46, height: 46)
                .background(KoalaTheme.amber.opacity(0.16), in: Circle())

            VStack(alignment: .leading, spacing: 5) {
                Text("Wake up with a quest")
                    .font(KoalaTypography.system(size: 21, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                Text("Sound and quest are separate choices for every alarm.")
                    .font(KoalaTypography.system(size: 14, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var emptyState: some View {
        HomeCard(padding: 24) {
            VStack(spacing: 16) {
                Image(systemName: "alarm.waves.left.and.right")
                    .font(KoalaTypography.system(size: 34, weight: .heavy))
                    .foregroundStyle(KoalaTheme.iris)
                    .frame(width: 70, height: 70)
                    .background(KoalaTheme.iris.opacity(0.12), in: Circle())

                VStack(spacing: 5) {
                    Text("No alarms yet")
                        .font(KoalaTypography.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                    Text("Create one, choose its sound, then choose what you’ll hunt for.")
                        .font(KoalaTypography.system(size: 14, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button {
                    editorSheet = WakeAlarmEditorSheet(alarm: nil)
                } label: {
                    Label("Add alarm", systemImage: "plus")
                        .font(KoalaTypography.system(size: 16, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(KoalaTheme.iris, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
        }
        .environment(\.colorScheme, .light)
    }

    private var noSnoozeNotice: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.fill")
                .foregroundStyle(KoalaTheme.teal)
            Text(
                "There’s no snooze. If you leave Koala before finishing the quest, "
                    + "a system backup alarm rings again."
            )
                .font(KoalaTypography.system(size: 13, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
    }
}

private struct WakeAlarmEditorSheet: Identifiable {
    let id = UUID()
    let alarm: WakeAlarm?
}

private struct WakeAlarmManagementRow: View {
    let alarm: WakeAlarm
    let onEdit: () -> Void
    let onSetEnabled: (Bool) -> Void
    let onRequestDelete: () -> Void

    var body: some View {
        HomeCard(padding: 18) {
            VStack(alignment: .leading, spacing: 15) {
                HStack(alignment: .top, spacing: 12) {
                    Button(action: onEdit) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(WakeAlarmPresentation.timeText(for: alarm))
                                .font(KoalaTypography.system(size: 36, weight: .heavy, design: .rounded))
                                .foregroundStyle(alarm.isEnabled ? KoalaTheme.ink : KoalaTheme.inkMuted)
                                .lineLimit(1)

                            Text(alarm.label.isEmpty ? "Wake up" : alarm.label)
                                .font(KoalaTypography.system(size: 15, weight: .bold))
                                .foregroundStyle(KoalaTheme.inkSub)
                                .lineLimit(1)

                            Text(WakeAlarmPresentation.scheduleSummary(for: alarm))
                                .font(KoalaTypography.system(size: 13, weight: .semibold))
                                .foregroundStyle(KoalaTheme.inkMuted)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Edits this alarm.")

                    Toggle(
                        "Alarm enabled",
                        isOn: Binding(
                            get: { alarm.isEnabled },
                            set: { newValue in onSetEnabled(newValue) }
                        )
                    )
                    .labelsHidden()
                    .tint(KoalaTheme.iris)

                    Menu {
                        Button(action: onEdit) {
                            Label("Edit", systemImage: "pencil")
                        }
                        Button(role: .destructive, action: onRequestDelete) {
                            Label("Delete", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(KoalaTypography.system(size: 17, weight: .heavy))
                            .foregroundStyle(KoalaTheme.inkSub)
                            .frame(width: 36, height: 36)
                            .background(KoalaTheme.cardTrack, in: Circle())
                    }
                    .accessibilityLabel("Alarm options")
                }

                Divider()

                HStack(spacing: 8) {
                    detailPill(
                        title: WakeAlarmPresentation.missionTitle(for: alarm.wakeMission),
                        symbol: missionSymbol,
                        tint: KoalaTheme.teal
                    )
                    detailPill(
                        title: AlarmSound.option(for: alarm.sound.soundID.rawValue).title,
                        symbol: "speaker.wave.2.fill",
                        tint: KoalaTheme.lavender
                    )
                    if alarm.isSleepTrackingEnabled {
                        detailPill(
                            title: "Sleep tracking",
                            symbol: "moon.zzz.fill",
                            tint: KoalaTheme.iris
                        )
                    }
                }
            }
        }
        .environment(\.colorScheme, .light)
        .opacity(alarm.isEnabled ? 1 : 0.72)
    }

    private func detailPill(title: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
            Text(title)
                .lineLimit(1)
        }
        .font(KoalaTypography.system(size: 11, weight: .bold))
        .foregroundStyle(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(tint.opacity(0.11), in: Capsule())
    }

    private var missionSymbol: String {
        switch alarm.wakeMission {
        case .objectHunt:
            "camera.viewfinder"
        case .makeBed:
            "bed.double.fill"
        case .handstand:
            "figure.gymnastics"
        }
    }
}
