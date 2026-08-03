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
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .padding(.bottom, 36)
                }
            }
            .navigationTitle("Alarms")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(KoalaTheme.appCanvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    AlarmNavigationTitle("Alarms")
                }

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
        WakeAlarmPresentation.alarmsOrderedByTime(alarms)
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
            VStack(alignment: .leading, spacing: 12) {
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

                detailPill(
                    title: WakeAlarmPresentation.missionTitle(for: alarm.wakeMission),
                    symbol: missionSymbol,
                    tint: KoalaTheme.teal
                )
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
        case .pool:
            "square.grid.2x2.fill"
        }
    }
}

struct AlarmNavigationTitle: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(KoalaTypography.system(size: 28, weight: .black, role: .display))
            .foregroundStyle(KoalaTheme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .accessibilityHidden(true)
    }
}
