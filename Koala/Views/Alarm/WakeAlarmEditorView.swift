import SwiftUI

/// Creates or edits a `WakeAlarm`. The editor only produces validated domain values;
/// its owner persists and schedules the result in `onSave`.
struct WakeAlarmEditorView: View {
    @Environment(\.dismiss) private var dismiss

    private let alarmID: AlarmID
    private let isEditing: Bool
    private let onSave: (WakeAlarm) -> Void
    private let onPreviewSound: (AlarmSound) -> Void

    @State private var draft: WakeAlarmDraft
    @State private var activeSheet: WakeAlarmEditorSheet?

    init(
        alarm: WakeAlarm? = nil,
        now: Date = .now,
        calendar: Calendar = .current,
        onSave: @escaping (WakeAlarm) -> Void,
        onPreviewSound: @escaping (AlarmSound) -> Void = { _ in }
    ) {
        alarmID = alarm?.id ?? AlarmID()
        isEditing = alarm != nil
        self.onSave = onSave
        self.onPreviewSound = onPreviewSound
        _draft = State(
            initialValue: WakeAlarmDraft(
                alarm: alarm,
                now: now,
                calendar: calendar
            )
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                KoalaTheme.appCanvas
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        scheduleCard
                        wakeChoicesCard

                        if let visibleValidationMessage {
                            Label(visibleValidationMessage, systemImage: "exclamationmark.triangle.fill")
                                .font(KoalaTypography.system(size: 13, weight: .semibold))
                                .foregroundStyle(KoalaTheme.amber)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 8)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .padding(.bottom, 12)
                }
            }
            .navigationTitle(isEditing ? "Edit alarm" : "New alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(KoalaTheme.appCanvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(KoalaTypography.symbol(size: 15, weight: .bold))
                    }
                    .accessibilityLabel("Cancel")
                }

                ToolbarItem(placement: .principal) {
                    AlarmNavigationTitle(isEditing ? "Edit alarm" : "New alarm")
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                saveButton
            }
            .navigationDestination(for: WakeAlarmEditorDestination.self) { destination in
                switch destination {
                case .sound:
                    WakeAlarmSoundPickerView(
                        selection: $draft.soundID,
                        onPreviewSound: onPreviewSound
                    )
                case .mission:
                    WakeMissionConfigurationView(
                        missionKinds: $draft.missionKinds,
                        objectHuntTargets: $draft.objectHuntTargets
                    )
                }
            }
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .wakeCheck:
                    WakeCheckSettingsSheet(selection: $draft.wakeCheckDelay)
                        .presentationDetents([.medium])
                        .presentationDragIndicator(.visible)
                }
            }
        }
    }

    private var scheduleCard: some View {
        HomeCard(padding: 18) {
            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    Image(systemName: "alarm.fill")
                        .font(KoalaTypography.symbol(size: 17, weight: .bold))
                        .foregroundStyle(KoalaTheme.amber)
                        .frame(width: 40, height: 40)
                        .background(KoalaTheme.amber.opacity(0.14), in: Circle())

                    TextField("Alarm name", text: $draft.label)
                        .font(KoalaTypography.system(size: 17, weight: .semibold))
                        .foregroundStyle(KoalaTheme.ink)
                        .textInputAutocapitalization(.sentences)
                }

                alarmDivider

                HStack {
                    Text("Time")
                        .font(KoalaTypography.system(size: 17, weight: .semibold))
                        .foregroundStyle(KoalaTheme.ink)

                    Spacer()

                    DatePicker(
                        "Time",
                        selection: alarmTimeBinding,
                        displayedComponents: .hourAndMinute
                    )
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .environment(\.locale, Locale.current.koala24HourClock)
                }

                alarmDivider

                Picker("Schedule", selection: $draft.scheduleKind) {
                    ForEach(WakeAlarmScheduleKind.allCases) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .pickerStyle(.segmented)

                if draft.scheduleKind == .oneTime {
                    HStack {
                        Text("Date")
                            .font(KoalaTypography.system(size: 17, weight: .semibold))
                            .foregroundStyle(KoalaTheme.ink)

                        Spacer()

                        DatePicker(
                            "Date",
                            selection: $draft.oneTimeDate,
                            displayedComponents: .date
                        )
                        .datePickerStyle(.compact)
                        .labelsHidden()
                    }
                } else {
                    weekdayPicker
                }
            }
        }
        .environment(\.colorScheme, .light)
    }

    private var wakeChoicesCard: some View {
        HomeCard(padding: 18) {
            VStack(spacing: 8) {
                NavigationLink(value: WakeAlarmEditorDestination.sound) {
                    WakeAlarmChoiceRow(
                        title: "Sound",
                        value: selectedSound.title,
                        symbol: selectedSound.symbol,
                        tint: selectedSound.tint
                    )
                }
                .buttonStyle(.plain)

                alarmDivider
                    .padding(.vertical, 6)

                NavigationLink(value: WakeAlarmEditorDestination.mission) {
                    WakeAlarmChoiceRow(
                        title: "Morning Quest",
                        value: missionSummary,
                        symbol: missionSummarySymbol,
                        tint: KoalaTheme.teal
                    )
                }
                .buttonStyle(.plain)

                alarmDivider
                    .padding(.vertical, 6)

                Button {
                    activeSheet = .wakeCheck
                } label: {
                    WakeAlarmChoiceRow(
                        title: "Wake Check",
                        value: draft.wakeCheckDelay?.alarmEditorSummary ?? "Off",
                        symbol: "alarm.waves.left.and.right.fill",
                        tint: KoalaTheme.coral
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("alarm-editor.wake-check")
                .accessibilityHint(
                    "Sets a simpler second alarm after the Morning Quest."
                )

                alarmDivider
                    .padding(.vertical, 6)

                Toggle(isOn: $draft.isSleepTrackingEnabled) {
                    HStack(spacing: 13) {
                        Image(systemName: "moon.zzz.fill")
                            .font(KoalaTypography.symbol(size: 17, weight: .bold))
                            .foregroundStyle(KoalaTheme.iris)
                            .frame(width: 40, height: 40)
                            .background(KoalaTheme.iris.opacity(0.14), in: Circle())

                        Text("Sleep tracking")
                            .font(KoalaTypography.system(size: 17, weight: .semibold))
                            .foregroundStyle(KoalaTheme.ink)
                    }
                }
                .tint(KoalaTheme.iris)

                alarmDivider
                    .padding(.vertical, 6)

                Toggle(isOn: $draft.isSnoozeEnabled) {
                    HStack(spacing: 13) {
                        Image(systemName: "moon.zzz.fill")
                            .font(KoalaTypography.symbol(size: 17, weight: .bold))
                            .foregroundStyle(KoalaTheme.lavender)
                            .frame(width: 40, height: 40)
                            .background(KoalaTheme.lavender.opacity(0.14), in: Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Snooze")
                                .font(KoalaTypography.system(size: 17, weight: .semibold))
                                .foregroundStyle(KoalaTheme.ink)
                            Text("Up to three 5-minute snoozes")
                                .font(KoalaTypography.system(size: 13, weight: .semibold))
                                .foregroundStyle(KoalaTheme.inkMuted)
                        }
                    }
                }
                .tint(KoalaTheme.iris)
                .accessibilityHint(
                    draft.isSnoozeEnabled
                        ? "The Morning Quest is still required after the third snooze."
                        : "The alarm goes directly to the Morning Quest."
                )
            }
        }
        .environment(\.colorScheme, .light)
    }

    private var weekdayPicker: some View {
        let weekdays = WakeAlarmPresentation.orderedWeekdays()
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach(weekdays, id: \.self) { weekday in
                let isSelected = draft.weekdays.contains(weekday)
                Button {
                    if isSelected, draft.weekdays.count == 1 {
                        return
                    }

                    if isSelected {
                        draft.weekdays.remove(weekday)
                    } else {
                        draft.weekdays.insert(weekday)
                    }
                    Haptics.impact(.light)
                } label: {
                    Text(WakeAlarmPresentation.veryShortWeekdayName(for: weekday))
                        .font(KoalaTypography.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(isSelected ? .white : KoalaTheme.inkSub)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(
                            isSelected ? KoalaTheme.iris : KoalaTheme.cardTrack,
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(WakeAlarmPresentation.fullWeekdayName(for: weekday))
                .accessibilityValue(isSelected ? "Selected" : "Not selected")
                .accessibilityHint(
                    isSelected && draft.weekdays.count == 1
                        ? "At least one repeat day is required."
                        : "Double tap to toggle this repeat day."
                )
            }
        }
    }

    private var selectedSound: AlarmSound {
        AlarmSound.option(for: draft.soundID.rawValue)
    }

    private var missionSummary: String {
        if draft.missionKinds.isEmpty {
            return "Choose Morning Quests"
        }
        if draft.missionKinds.contains(.objectHunt), draft.objectHuntTargets.isEmpty {
            return "Choose objects"
        }
        if draft.missionKinds.count == 1 {
            return draft.orderedMissionKinds[0].title
        }
        return "\(draft.missionKinds.count) Morning Quests"
    }

    private var missionSummarySymbol: String {
        draft.missionKinds.count == 1
            ? draft.orderedMissionKinds[0].symbol
            : "square.grid.2x2.fill"
    }

    private var alarmTimeBinding: Binding<Date> {
        draft.scheduleKind == .oneTime
            ? $draft.oneTimeDate
            : $draft.repeatingTime
    }

    private var alarmDivider: some View {
        Divider()
            .overlay(KoalaTheme.cardTrack)
    }

    private var validationMessage: String? {
        if draft.scheduleKind == .oneTime,
           draft.oneTimeDate <= Date().addingTimeInterval(30) {
            return "Choose a one-time alarm in the future."
        }
        if draft.scheduleKind == .repeating, draft.weekdays.isEmpty {
            return "Choose at least one repeat day."
        }
        if draft.missionKinds.isEmpty {
            return "Choose at least one Morning Quest."
        }
        if draft.missionKinds.contains(.objectHunt), draft.objectHuntTargets.isEmpty {
            return "Choose at least one Object Hunt target."
        }
        return nil
    }

    private var visibleValidationMessage: String? {
        if draft.missionKinds.contains(.objectHunt), draft.objectHuntTargets.isEmpty {
            return nil
        }
        return validationMessage
    }

    private var canSave: Bool {
        validationMessage == nil && draft.makeAlarm(id: alarmID) != nil
    }

    private var saveButton: some View {
        Button(action: save) {
            Text(isEditing ? "Save changes" : "Save alarm")
                .font(KoalaTypography.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(
                    canSave ? KoalaTheme.iris : KoalaTheme.inkMuted,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .disabled(!canSave)
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(KoalaTheme.appCanvas)
    }

    private func save() {
        guard let alarm = draft.makeAlarm(id: alarmID) else { return }
        onSave(alarm)
        dismiss()
    }
}

struct WakeAlarmSoundPickerView: View {
    @Binding var selection: AlarmSoundID
    let onPreviewSound: (AlarmSound) -> Void

    init(
        selection: Binding<AlarmSoundID>,
        onPreviewSound: @escaping (AlarmSound) -> Void = { _ in }
    ) {
        _selection = selection
        self.onPreviewSound = onPreviewSound
    }

    var body: some View {
        ZStack {
            KoalaTheme.appCanvas
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(AlarmSound.options) { sound in
                        soundRow(sound)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
            }
        }
        .navigationTitle("Alarm sound")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.light, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                AlarmNavigationTitle("Alarm sound")
            }
        }
    }

    private func soundRow(_ sound: AlarmSound) -> some View {
        let isSelected = selection.rawValue == sound.id

        return Button {
            selection = AlarmSoundID(sound.id)
            onPreviewSound(sound)
            Haptics.impact(.light)
        } label: {
            HStack(spacing: 13) {
                Image(systemName: sound.symbol)
                    .font(KoalaTypography.system(size: 18, weight: .heavy))
                    .foregroundStyle(sound.tint)
                    .frame(width: 44, height: 44)
                    .background(sound.tint.opacity(0.14), in: Circle())

                Text(sound.title)
                    .font(KoalaTypography.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)

                Spacer(minLength: 8)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(KoalaTypography.system(size: 23, weight: .semibold))
                    .foregroundStyle(isSelected ? KoalaTheme.goodGreen : KoalaTheme.inkMuted.opacity(0.5))
            }
            .padding(16)
            .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(isSelected ? sound.tint.opacity(0.55) : .clear, lineWidth: 2)
            }
        }
        .buttonStyle(.plain)
        .environment(\.colorScheme, .light)
        .accessibilityLabel(sound.title)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityHint("Selects this alarm sound and plays a preview.")
    }
}

private enum WakeMissionPreview: Identifiable {
    case objectHunt(ObjectHuntTarget)
    case handstand(HandstandMissionConfiguration)

    var id: String {
        switch self {
        case .objectHunt(let target):
            "object-hunt-\(target.rawValue)"
        case .handstand(let configuration):
            "handstand-\(configuration.preparationDurationSeconds)-\(configuration.holdDurationSeconds)-\(configuration.supportPolicy.rawValue)"
        }
    }
}

private enum WakeMissionConfigurationSheet: String, Identifiable {
    case objectHuntTargets

    var id: String { rawValue }
}

struct WakeMissionConfigurationView: View {
    @Environment(\.dismiss) private var dismiss

    @Binding var missionKinds: Set<WakeAlarmMissionKind>
    @Binding var objectHuntTargets: Set<ObjectHuntTarget>
    @State private var activePreview: WakeMissionPreview?
    @State private var activeSheet: WakeMissionConfigurationSheet?

    var body: some View {
        ZStack {
            KoalaTheme.appCanvas
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    WakeMissionSelectionGrid(
                        selectedKinds: $missionKinds,
                        detail: \.alarmEditorDetail,
                        configurationLabel: configurationLabel,
                        configurationAction: configure
                    )
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .padding(.bottom, 84)
            }
        }
        .navigationTitle("Morning Quest")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.light, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                AlarmNavigationTitle("Morning Quest")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            footerActions
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .objectHuntTargets:
                ObjectHuntMissionConfigurationView(
                    selectedTargets: $objectHuntTargets
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
        }
        .fullScreenCover(item: $activePreview) { preview in
            switch preview {
            case .objectHunt(let target):
                ObjectHuntMissionView(
                    previewing: target,
                    availableTargets: objectHuntTargets
                ) {
                    activePreview = nil
                }
                .preferredColorScheme(.dark)
            case .handstand(let configuration):
                HandstandMissionView(previewing: configuration) {
                    activePreview = nil
                }
                .preferredColorScheme(.dark)
            }
        }
    }

    private var objectHuntSelectionSummary: String {
        if objectHuntTargets.isEmpty {
            return "Choose objects"
        }
        let count = objectHuntTargets.count
        return "\(count) \(count == 1 ? "object" : "objects")"
    }

    private func configurationLabel(_ kind: WakeAlarmMissionKind) -> String? {
        kind == .objectHunt ? objectHuntSelectionSummary : nil
    }

    private func configure(_ kind: WakeAlarmMissionKind) {
        guard kind == .objectHunt else { return }
        missionKinds.insert(.objectHunt)
        activeSheet = .objectHuntTargets
        Haptics.impact(.light)
    }

    private var previewTarget: ObjectHuntTarget? {
        ObjectHuntTarget.objectHuntCases.first(where: objectHuntTargets.contains)
    }

    private func preview(_ kind: WakeAlarmMissionKind) {
        switch kind {
        case .objectHunt:
            guard let previewTarget else {
                configure(.objectHunt)
                return
            }
            activePreview = .objectHunt(previewTarget)
        case .makeBed:
            activePreview = .objectHunt(.madeBed)
        case .handstand:
            activePreview = .handstand(.provisionalDefault)
        }
        Haptics.impact(.medium)
    }

    private var footerActions: some View {
        VStack(spacing: 10) {
            previewControl
            doneButton
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(KoalaTheme.appCanvas)
    }

    @ViewBuilder
    private var previewControl: some View {
        let kinds = WakeAlarmMissionKind.allCases.filter(missionKinds.contains)

        if kinds.count > 1 {
            Menu {
                ForEach(kinds) { kind in
                    Button {
                        preview(kind)
                    } label: {
                        Label("Preview \(kind.title)", systemImage: kind.symbol)
                    }
                }
            } label: {
                previewButtonLabel("Preview a Morning Quest")
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows the selected Morning Quests available to preview.")
        } else {
            Button {
                guard let kind = kinds.first else { return }
                preview(kind)
            } label: {
                previewButtonLabel(
                    kinds.first.map { "Preview \($0.title)" }
                        ?? "Preview a Morning Quest"
                )
            }
            .buttonStyle(.plain)
            .disabled(kinds.isEmpty)
            .opacity(kinds.isEmpty ? 0.48 : 1)
            .accessibilityHint("Opens a safe preview without completing a live Morning Quest.")
        }
    }

    private func previewButtonLabel(_ title: String) -> some View {
        Label(title, systemImage: "play.fill")
            .font(KoalaTypography.system(size: 16, weight: .heavy))
            .foregroundStyle(KoalaTheme.iris)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(KoalaTheme.cardSurface, in: Capsule())
            .overlay {
                Capsule()
                    .stroke(KoalaTheme.iris.opacity(0.42), lineWidth: 1.5)
            }
    }

    private var doneButton: some View {
        Button {
            dismiss()
        } label: {
            Label(doneButtonTitle, systemImage: "checkmark")
                .font(KoalaTypography.system(size: 17, weight: .heavy))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(
                    canFinish ? KoalaTheme.iris : KoalaTheme.inkMuted,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .disabled(!canFinish)
        .accessibilityHint("Keeps the selected Morning Quests.")
    }

    private var doneButtonTitle: String {
        let count = missionKinds.count
        return "Use \(count) \(count == 1 ? "Morning Quest" : "Morning Quests")"
    }

    private var canFinish: Bool {
        !missionKinds.isEmpty
            && (!missionKinds.contains(.objectHunt) || !objectHuntTargets.isEmpty)
    }
}

struct WakeMissionSelectionGrid: View {
    @Binding var selectedKinds: Set<WakeAlarmMissionKind>
    let detail: KeyPath<WakeAlarmMissionKind, String>
    var configurationLabel: ((WakeAlarmMissionKind) -> String?)?
    var configurationAction: ((WakeAlarmMissionKind) -> Void)?

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Select one or more")
                .font(KoalaTypography.style(.subheadline, weight: .heavy))
                .foregroundStyle(KoalaTheme.ink)

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(WakeAlarmMissionKind.allCases) { kind in
                    WakeMissionSelectionCard(
                        kind: kind,
                        detail: kind[keyPath: detail],
                        isSelected: selectedKinds.contains(kind),
                        selectionAction: { toggle(kind) },
                        configurationLabel: configurationLabel?(kind),
                        configurationAction: configurationAction.map { action in
                            { action(kind) }
                        }
                    )
                }
            }
        }
    }

    private func toggle(_ kind: WakeAlarmMissionKind) {
        if selectedKinds.contains(kind) {
            selectedKinds.remove(kind)
        } else {
            selectedKinds.insert(kind)
        }
        Haptics.impact(.light)
    }
}

private struct WakeMissionSelectionCard: View {
    let kind: WakeAlarmMissionKind
    let detail: String
    let isSelected: Bool
    let selectionAction: () -> Void
    let configurationLabel: String?
    let configurationAction: (() -> Void)?

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomLeading) {
                Button(action: selectionAction) {
                    ZStack(alignment: .topLeading) {
                        Image(kind.artworkAssetName)
                            .resizable()
                            .scaledToFill()
                            .frame(
                                width: geometry.size.width,
                                height: geometry.size.height
                            )
                            .clipped()

                        LinearGradient(
                            colors: [
                                Color.black.opacity(0.64),
                                Color.black.opacity(0.08),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .center
                        )

                        Text(kind.title)
                            .font(KoalaTypography.system(size: 20, weight: .black, role: .display))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .minimumScaleFactor(0.78)
                            .padding(14)
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .background(KoalaTheme.nightDeep)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(isSelected ? Color.white : Color.clear, lineWidth: 2)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .stroke(
                                isSelected ? KoalaTheme.iris : Color.black.opacity(0.07),
                                lineWidth: isSelected ? 4 : 1
                            )
                            .padding(isSelected ? -4 : 0)
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                }
                .buttonStyle(WakeMissionCardPressStyle())
                .accessibilityLabel(kind.title)
                .accessibilityValue(isSelected ? "Selected" : "Not selected")
                .accessibilityHint("\(detail). Double tap to toggle.")

                if let configurationLabel, let configurationAction {
                    Button(action: configurationAction) {
                        Label(configurationLabel, systemImage: "slider.horizontal.3")
                            .font(KoalaTypography.system(size: 11, weight: .heavy))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 32)
                            .background(Color.black.opacity(0.62), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(12)
                    .accessibilityLabel("Configure Object Hunt")
                    .accessibilityValue(configurationLabel)
                    .accessibilityHint("Opens the Object Hunt object picker.")
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

private struct WakeMissionCardPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .brightness(configuration.isPressed ? -0.035 : 0)
            .animation(
                reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.78),
                value: configuration.isPressed
            )
    }
}

struct ObjectHuntMissionConfigurationView: View {
    @Binding var selectedTargets: Set<ObjectHuntTarget>
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            ZStack {
                KoalaTheme.appCanvas
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        selectionControls
                        targetGrid
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 16)
                    .padding(.bottom, 88)
                }
            }
            .navigationTitle("Choose objects")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    AlarmNavigationTitle("Choose objects")
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                doneButton
            }
        }
    }

    private var selectionControls: some View {
        HStack {
            Text("\(selectedTargets.count) selected")
                .font(KoalaTypography.system(size: 15, weight: .bold))
                .foregroundStyle(KoalaTheme.inkSub)
                .accessibilityLabel("Selected objects")
                .accessibilityValue(
                    "\(selectedTargets.count) of \(ObjectHuntTarget.objectHuntCases.count) selected"
                )

            Spacer()

            Button(selectedTargets.count == ObjectHuntTarget.objectHuntCases.count ? "Deselect all" : "Select all") {
                if selectedTargets.count == ObjectHuntTarget.objectHuntCases.count {
                    selectedTargets.removeAll()
                } else {
                    selectedTargets = Set(ObjectHuntTarget.objectHuntCases)
                }
                Haptics.impact(.light)
            }
            .font(KoalaTypography.system(size: 15, weight: .bold))
            .foregroundStyle(KoalaTheme.teal)
            .frame(minHeight: 44)
            .accessibilityHint(
                selectedTargets.count == ObjectHuntTarget.objectHuntCases.count
                    ? "Removes every object from the eligible pool."
                    : "Adds every object to the eligible pool."
            )
        }
        .padding(.horizontal, 4)
        .accessibilitySortPriority(3)
    }

    private var targetGrid: some View {
        let columnCount = dynamicTypeSize.isAccessibilitySize ? 1 : 3
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: columnCount)

        return LazyVGrid(columns: columns, spacing: 10) {
            ForEach(ObjectHuntTarget.objectHuntCases) { target in
                targetCell(target)
            }
        }
        .accessibilitySortPriority(2)
    }

    private func targetCell(_ target: ObjectHuntTarget) -> some View {
        let isSelected = selectedTargets.contains(target)

        return Button {
            if isSelected {
                selectedTargets.remove(target)
            } else {
                selectedTargets.insert(target)
            }
            Haptics.impact(.light)
        } label: {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 8) {
                    Text(target.emoji)
                        .font(KoalaTypography.system(size: 35))
                        .frame(height: 45)

                    Text(target.displayName)
                        .font(KoalaTypography.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                        .multilineTextAlignment(.center)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: .infinity)
                .frame(
                    minHeight: dynamicTypeSize.isAccessibilitySize ? 132 : 112
                )
                .padding(.horizontal, 7)
                .background(
                    KoalaTheme.cardSurface,
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(
                            isSelected ? KoalaTheme.goodGreen.opacity(0.55) : .clear,
                            lineWidth: 2
                        )
                }

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(KoalaTypography.system(size: 12, weight: .black))
                        .foregroundStyle(KoalaTheme.goodGreen)
                        .frame(width: 28, height: 28)
                        .background(KoalaTheme.goodGreen.opacity(0.14), in: Circle())
                        .padding(7)
                }
            }
        }
        .buttonStyle(.plain)
        .environment(\.colorScheme, .light)
        .accessibilityLabel("\(target.displayName). \(target.accessibilityDescription)")
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityHint("Toggles this object in the Object Hunt rotation.")
    }

    private var doneButton: some View {
        Button {
            dismiss()
        } label: {
            Text(selectedTargets.isEmpty ? "Select at least one object" : "Done")
                .font(KoalaTypography.system(size: 17, weight: .heavy))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(
                    selectedTargets.isEmpty ? KoalaTheme.inkMuted : KoalaTheme.teal,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .disabled(selectedTargets.isEmpty)
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(KoalaTheme.nightDeep.opacity(0.96))
        .accessibilityHint("Closes the object picker and keeps these selected objects.")
    }
}

private enum WakeAlarmEditorDestination: Hashable {
    case sound
    case mission
}

private enum WakeAlarmEditorSheet: String, Identifiable {
    case wakeCheck

    var id: String { rawValue }
}

enum WakeAlarmMissionKind: String, CaseIterable, Identifiable, Hashable {
    case objectHunt
    case makeBed
    case handstand

    var id: String { rawValue }

    var title: String {
        switch self {
        case .objectHunt: "Object Hunt"
        case .makeBed: "Make the Bed"
        case .handstand: "Handstand"
        }
    }

    var symbol: String {
        switch self {
        case .objectHunt: "camera.viewfinder"
        case .makeBed: "bed.double.fill"
        case .handstand: "figure.gymnastics"
        }
    }

    var artworkAssetName: String {
        switch self {
        case .objectHunt: "QuestCardObjectHunt"
        case .makeBed: "QuestCardMakeBed"
        case .handstand: "QuestCardHandstand"
        }
    }

    var alarmEditorDetail: String {
        switch self {
        case .objectHunt: "Find a randomly chosen object."
        case .makeBed: "Make your bed, then prove it with one photo."
        case .handstand: "Do a handstand against a wall"
        }
    }

    var onboardingDetail: String {
        switch self {
        case .objectHunt: "Find and scan an object in your room"
        case .makeBed: "Get up and show your finished bed"
        case .handstand: "Do a handstand against a wall"
        }
    }
}

enum WakeAlarmScheduleKind: String, CaseIterable, Identifiable {
    case oneTime
    case repeating

    var id: String { rawValue }

    var title: String {
        switch self {
        case .oneTime: "One time"
        case .repeating: "Repeat"
        }
    }
}

struct WakeAlarmDraft {
    var label: String
    var isEnabled: Bool
    var scheduleKind: WakeAlarmScheduleKind
    var oneTimeDate: Date
    var repeatingTime: Date
    var weekdays: Set<AlarmWeekday>
    var soundID: AlarmSoundID
    var missionKinds: Set<WakeAlarmMissionKind>
    var objectHuntTargets: Set<ObjectHuntTarget>
    var wakeCheckDelay: WakeCheckDelay?
    var isSnoozeEnabled: Bool
    var isSleepTrackingEnabled: Bool

    var orderedMissionKinds: [WakeAlarmMissionKind] {
        WakeAlarmMissionKind.allCases.filter(missionKinds.contains)
    }

    init(alarm: WakeAlarm?, now: Date, calendar: Calendar) {
        let defaultWakeDate = Self.defaultWakeDate(after: now, calendar: calendar)

        label = alarm?.label ?? "Morning alarm"
        isEnabled = alarm?.isEnabled ?? true
        oneTimeDate = defaultWakeDate
        repeatingTime = defaultWakeDate
        weekdays = Set(AlarmWeekday.allCases)
        soundID = alarm?.sound.soundID ?? AlarmSoundID(AlarmSound.defaultID)
        missionKinds = [.objectHunt]
        // Object ownership is an explicit user choice. A new alarm must not assume
        // every supported target is available in the user's home.
        objectHuntTargets = []
        wakeCheckDelay = alarm?.wakeCheckDelay
        isSnoozeEnabled = alarm?.isSnoozeEnabled ?? true
        isSleepTrackingEnabled = alarm?.isSleepTrackingEnabled ?? false
        scheduleKind = .repeating

        guard let alarm else { return }

        switch alarm.wakeMission {
        case let .objectHunt(configuration):
            missionKinds = [.objectHunt]
            objectHuntTargets = configuration.targetPool
        case .makeBed:
            missionKinds = [.makeBed]
        case .handstand:
            missionKinds = [.handstand]
        case let .pool(pool):
            missionKinds = Set(
                pool.missions.compactMap { selection in
                    switch selection {
                    case let .objectHunt(configuration):
                        objectHuntTargets = configuration.targetPool
                        return .objectHunt
                    case .makeBed:
                        return .makeBed
                    case .handstand:
                        return .handstand
                    case .pool:
                        return nil
                    }
                }
            )
        }

        switch alarm.schedule {
        case let .oneTime(schedule):
            scheduleKind = .oneTime
            oneTimeDate = schedule.fireDate
            repeatingTime = schedule.fireDate

        case let .repeating(schedule):
            scheduleKind = .repeating
            weekdays = schedule.weekdays
            repeatingTime = calendar.date(
                bySettingHour: schedule.time.hour,
                minute: schedule.time.minute,
                second: 0,
                of: now
            ) ?? defaultWakeDate
        }
    }

    func makeAlarm(id: AlarmID, calendar: Calendar = .current) -> WakeAlarm? {
        let schedule: AlarmSchedule

        switch scheduleKind {
        case .oneTime:
            schedule = .oneTime(OneTimeAlarmSchedule(fireDate: oneTimeDate))

        case .repeating:
            let components = calendar.dateComponents([.hour, .minute], from: repeatingTime)
            guard
                let hour = components.hour,
                let minute = components.minute,
                let localTime = try? AlarmLocalTime(hour: hour, minute: minute),
                let repeatingSchedule = try? RepeatingAlarmSchedule(
                    time: localTime,
                    weekdays: weekdays
                )
            else {
                return nil
            }
            schedule = .repeating(repeatingSchedule)
        }

        let selections: [WakeMissionSelection] = orderedMissionKinds.compactMap { kind in
            switch kind {
            case .objectHunt:
                guard let configuration = try? ObjectHuntConfiguration(
                    targetPool: objectHuntTargets
                ) else {
                    return nil
                }
                return .objectHunt(configuration)
            case .makeBed:
                return .makeBed
            case .handstand:
                return .handstand(.provisionalDefault)
            }
        }
        guard
            selections.count == missionKinds.count,
            let wakeMission = try? WakeMissionSelection.combining(selections)
        else {
            return nil
        }

        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        return WakeAlarm(
            id: id,
            label: trimmedLabel.isEmpty ? "Wake up" : trimmedLabel,
            isEnabled: isEnabled,
            schedule: schedule,
            sound: AlarmSoundSelection(soundID: soundID),
            wakeMission: wakeMission,
            wakeCheckDelay: wakeCheckDelay,
            isSnoozeEnabled: isSnoozeEnabled,
            isSleepTrackingEnabled: isSleepTrackingEnabled
        )
    }

    private static func defaultWakeDate(after now: Date, calendar: Calendar) -> Date {
        let todayAtSeven = calendar.date(
            bySettingHour: 7,
            minute: 0,
            second: 0,
            of: now
        ) ?? now.addingTimeInterval(3_600)

        if todayAtSeven > now.addingTimeInterval(60) {
            return todayAtSeven
        }
        return calendar.date(byAdding: .day, value: 1, to: todayAtSeven)
            ?? now.addingTimeInterval(24 * 3_600)
    }
}

private struct WakeCheckSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: WakeCheckDelay?

    private var isEnabled: Binding<Bool> {
        Binding(
            get: { selection != nil },
            set: { isEnabled in
                selection = isEnabled ? (selection ?? .tenMinutes) : nil
            }
        )
    }

    private var selectedDelay: Binding<WakeCheckDelay> {
        Binding(
            get: { selection ?? .tenMinutes },
            set: { selection = $0 }
        )
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Wake Check")
                        .font(KoalaTypography.textStyle(.sectionTitle))
                        .foregroundStyle(KoalaTheme.ink)
                        .accessibilityAddTraits(.isHeader)

                    Text(
                        "A simpler second alarm after your Morning Quest helps make sure you stay up."
                    )
                    .font(KoalaTypography.style(.subheadline))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
                }

                Toggle(isOn: isEnabled) {
                    HStack(spacing: 13) {
                        Image(systemName: "alarm.waves.left.and.right.fill")
                            .font(KoalaTypography.symbol(size: 18, weight: .bold))
                            .foregroundStyle(KoalaTheme.coral)
                            .frame(width: 42, height: 42)
                            .background(KoalaTheme.coral.opacity(0.14), in: Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Enable Wake Check")
                                .font(KoalaTypography.style(.headline, weight: .bold))
                                .foregroundStyle(KoalaTheme.ink)
                            Text("Type a quick phrase to dismiss it")
                                .font(KoalaTypography.style(.caption))
                                .foregroundStyle(KoalaTheme.inkMuted)
                        }
                    }
                }
                .tint(KoalaTheme.iris)
                .accessibilityIdentifier("wake-check-settings.enabled")

                if selection != nil {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("When should it ring?")
                            .font(KoalaTypography.style(.subheadline, weight: .bold))
                            .foregroundStyle(KoalaTheme.ink)

                        Picker("Wake Check delay", selection: selectedDelay) {
                            ForEach(WakeCheckDelay.allCases) { delay in
                                Text(delay.title).tag(delay)
                            }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("wake-check-settings.delay")
                    }
                }

                Spacer(minLength: 0)

                Button {
                    dismiss()
                } label: {
                    Text("Done")
                        .font(KoalaTypography.style(.headline, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(KoalaTheme.iris, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("wake-check-settings.done")
            }
            .padding(.horizontal, 22)
            .padding(.top, 12)
            .padding(.bottom, 18)
            .background(KoalaTheme.appCanvas.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .principal) {
                    AlarmNavigationTitle("Wake Check")
                }
            }
            .toolbarColorScheme(.light, for: .navigationBar)
        }
        .preferredColorScheme(.light)
        .accessibilityIdentifier("wake-check-settings")
    }
}

private struct WakeAlarmChoiceRow: View {
    let title: String
    let value: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: symbol)
                .font(KoalaTypography.system(size: 17, weight: .heavy))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(KoalaTypography.system(size: 13, weight: .bold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                Text(value)
                    .font(KoalaTypography.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
            }

            Spacer(minLength: 8)

            Image(systemName: "chevron.right")
                .font(KoalaTypography.system(size: 13, weight: .heavy))
                .foregroundStyle(KoalaTheme.inkMuted)
        }
        .contentShape(Rectangle())
    }
}
