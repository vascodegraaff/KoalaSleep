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
                        trackingCard
                        noSnoozeCard

                        if let validationMessage {
                            Label(validationMessage, systemImage: "exclamationmark.triangle.fill")
                                .font(KoalaTypography.system(size: 13, weight: .semibold))
                                .foregroundStyle(KoalaTheme.amber)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 8)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .padding(.bottom, 36)
                }
            }
            .navigationTitle(isEditing ? "Edit alarm" : "New alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(KoalaTheme.appCanvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .font(KoalaTypography.style(.body, weight: .bold))
                        .disabled(!canSave)
                }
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
                        missionKind: $draft.missionKind,
                        objectHuntTargets: $draft.objectHuntTargets
                    )
                }
            }
        }
    }

    private var scheduleCard: some View {
        WakeAlarmEditorCard(title: "Alarm", symbol: "alarm.fill", tint: KoalaTheme.amber) {
            VStack(spacing: 16) {
                Toggle(isOn: $draft.isEnabled) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Alarm enabled")
                            .font(KoalaTypography.system(size: 17, weight: .bold))
                            .foregroundStyle(KoalaTheme.ink)
                        Text("You can turn it off later without deleting it.")
                            .font(KoalaTypography.system(size: 13, weight: .semibold))
                            .foregroundStyle(KoalaTheme.inkMuted)
                    }
                }
                .tint(KoalaTheme.iris)

                alarmDivider

                VStack(alignment: .leading, spacing: 7) {
                    Text("Label")
                        .font(KoalaTypography.system(size: 13, weight: .bold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                    TextField("Morning alarm", text: $draft.label)
                        .font(KoalaTypography.system(size: 17, weight: .bold))
                        .foregroundStyle(KoalaTheme.ink)
                        .textInputAutocapitalization(.sentences)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 12)
                        .background(KoalaTheme.cardTrack, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                alarmDivider

                Picker("Schedule", selection: $draft.scheduleKind) {
                    ForEach(WakeAlarmScheduleKind.allCases) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .pickerStyle(.segmented)

                if draft.scheduleKind == .oneTime {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Date & time")
                            .font(KoalaTypography.system(size: 13, weight: .bold))
                            .foregroundStyle(KoalaTheme.inkMuted)
                        DatePicker(
                            "Date and time",
                            selection: $draft.oneTimeDate,
                            displayedComponents: [.date, .hourAndMinute]
                        )
                        .datePickerStyle(.compact)
                        .labelsHidden()
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Wake time")
                                .font(KoalaTypography.system(size: 13, weight: .bold))
                                .foregroundStyle(KoalaTheme.inkMuted)
                            Spacer()
                            DatePicker(
                                "Wake time",
                                selection: $draft.repeatingTime,
                                displayedComponents: .hourAndMinute
                            )
                            .labelsHidden()
                            .datePickerStyle(.compact)
                        }

                        weekdayPicker

                        Text(WakeAlarmPresentation.weekdaySummary(for: draft.weekdays))
                            .font(KoalaTypography.system(size: 13, weight: .semibold))
                            .foregroundStyle(KoalaTheme.inkSub)
                    }
                }
            }
        }
    }

    private var wakeChoicesCard: some View {
        WakeAlarmEditorCard(title: "Wake-up choices", symbol: "sunrise.fill", tint: KoalaTheme.teal) {
            VStack(spacing: 4) {
                NavigationLink(value: WakeAlarmEditorDestination.sound) {
                    WakeAlarmChoiceRow(
                        title: "Sound",
                        value: selectedSound.title,
                        detail: "What you’ll hear",
                        symbol: selectedSound.symbol,
                        tint: selectedSound.tint
                    )
                }
                .buttonStyle(.plain)

                alarmDivider
                    .padding(.vertical, 6)

                NavigationLink(value: WakeAlarmEditorDestination.mission) {
                    WakeAlarmChoiceRow(
                        title: "Quest",
                        value: draft.missionKind.title,
                        detail: missionDetail,
                        symbol: draft.missionKind.symbol,
                        tint: KoalaTheme.teal
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var trackingCard: some View {
        WakeAlarmEditorCard(title: "After waking", symbol: "moon.zzz.fill", tint: KoalaTheme.iris) {
            Toggle(isOn: $draft.isSleepTrackingEnabled) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sleep tracking")
                        .font(KoalaTypography.system(size: 17, weight: .bold))
                        .foregroundStyle(KoalaTheme.ink)
                    Text(
                        draft.isSleepTrackingEnabled
                            ? "Show your sleep summary after the quest when a sleep session is active."
                            : "Optional — the alarm and quest work without tracking sleep."
                    )
                    .font(KoalaTypography.system(size: 13, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(KoalaTheme.iris)
        }
    }

    private var noSnoozeCard: some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: "lock.fill")
                .font(KoalaTypography.system(size: 16, weight: .heavy))
                .foregroundStyle(KoalaTheme.coral)
                .frame(width: 36, height: 36)
                .background(KoalaTheme.coral.opacity(0.13), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text("No snooze")
                    .font(KoalaTypography.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                Text(
                    "Finish \(draft.missionKind.title) to end the wake-up. "
                        + "If you leave Koala, a system backup alarm rings again."
                )
                    .font(KoalaTypography.system(size: 13, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(18)
        .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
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

    private var missionDetail: String {
        switch draft.missionKind {
        case .objectHunt:
            let count = draft.objectHuntTargets.count
            return count == 1 ? "Random from 1 object" : "Random from \(count) objects"
        case .makeBed:
            return "Take one photo of your made bed"
        case .handstand:
            return "Do a handstand against a wall"
        }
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
        if draft.missionKind == .objectHunt, draft.objectHuntTargets.isEmpty {
            return "Choose at least one Object Hunt target."
        }
        return nil
    }

    private var canSave: Bool {
        validationMessage == nil && draft.makeAlarm(id: alarmID) != nil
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
                    Text("Sound and quest are independent. Tap a sound to choose it for this alarm.")
                        .font(KoalaTypography.system(size: 14, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)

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

                VStack(alignment: .leading, spacing: 4) {
                    Text(sound.title)
                        .font(KoalaTypography.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                    Text(sound.detail)
                        .font(KoalaTypography.system(size: 13, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }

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
    @Binding var missionKind: WakeAlarmMissionKind
    @Binding var objectHuntTargets: Set<ObjectHuntTarget>
    @State private var activePreview: WakeMissionPreview?
    @State private var activeSheet: WakeMissionConfigurationSheet?

    var body: some View {
        ZStack {
            KoalaTheme.appCanvas
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    missionChoice(
                        .objectHunt,
                        detail: "Find a randomly chosen object."
                    )

                    missionChoice(
                        .makeBed,
                        detail: "Make your bed, then prove it with one photo."
                    )

                    missionChoice(
                        .handstand,
                        detail: "Do a handstand against a wall"
                    )
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .padding(.bottom, 84)
            }
        }
        .navigationTitle("Wake-up quest")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.light, for: .navigationBar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            previewButton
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
                ObjectHuntMissionView(previewing: target) {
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

    private func missionChoice(
        _ kind: WakeAlarmMissionKind,
        detail: String
    ) -> some View {
        let isSelected = missionKind == kind

        return VStack(spacing: 0) {
            Button {
                missionKind = kind
                Haptics.impact(.light)
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: kind.symbol)
                        .font(KoalaTypography.system(size: 21, weight: .heavy))
                        .foregroundStyle(KoalaTheme.teal)
                        .frame(width: 48, height: 48)
                        .background(KoalaTheme.teal.opacity(0.14), in: Circle())

                    VStack(alignment: .leading, spacing: 4) {
                        Text(kind.title)
                            .font(KoalaTypography.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundStyle(KoalaTheme.ink)
                        Text(detail)
                            .font(KoalaTypography.system(size: 13, weight: .semibold))
                            .foregroundStyle(KoalaTheme.inkMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 8)

                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(KoalaTypography.system(size: 24, weight: .semibold))
                        .foregroundStyle(isSelected ? KoalaTheme.goodGreen : KoalaTheme.inkMuted.opacity(0.5))
                }
                .padding(18)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(kind.title). \(detail)")
            .accessibilityValue(isSelected ? "Selected quest" : "Not selected")
            .accessibilityHint("Selects this wake-up quest.")

            if kind == .objectHunt, isSelected {
                Divider()
                    .padding(.horizontal, 18)

                objectHuntSelectionRow
            }
        }
        .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(isSelected ? KoalaTheme.goodGreen.opacity(0.5) : .clear, lineWidth: 2)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .environment(\.colorScheme, .light)
    }

    private var objectHuntSelectionRow: some View {
        Button {
            activeSheet = .objectHuntTargets
            Haptics.impact(.light)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "square.grid.2x2.fill")
                    .font(KoalaTypography.system(size: 14, weight: .heavy))
                    .foregroundStyle(KoalaTheme.teal)

                Text("Objects")
                    .font(KoalaTypography.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)

                Spacer(minLength: 8)

                Text(objectHuntSelectionSummary)
                    .font(KoalaTypography.system(size: 13, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)

                Image(systemName: "chevron.right")
                    .font(KoalaTypography.system(size: 12, weight: .heavy))
                    .foregroundStyle(KoalaTheme.teal)
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Objects")
        .accessibilityValue(objectHuntSelectionSummary)
        .accessibilityHint("Opens a sheet where you can select the objects used for Object Hunt.")
    }

    private var objectHuntSelectionSummary: String {
        if objectHuntTargets.isEmpty {
            return "None selected"
        }
        return "\(objectHuntTargets.count) selected"
    }

    private var previewTarget: ObjectHuntTarget? {
        ObjectHuntTarget.objectHuntCases.first(where: objectHuntTargets.contains)
    }

    private var previewButton: some View {
        Button {
            switch missionKind {
            case .objectHunt:
                guard let previewTarget else { return }
                activePreview = .objectHunt(previewTarget)
            case .makeBed:
                activePreview = .objectHunt(.madeBed)
            case .handstand:
                activePreview = .handstand(.provisionalDefault)
            }
            Haptics.impact(.medium)
        } label: {
            Label(previewButtonTitle, systemImage: previewButtonSymbol)
                .font(KoalaTypography.system(size: 17, weight: .heavy))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(
                    canPreview ? KoalaTheme.teal : KoalaTheme.inkMuted,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .disabled(!canPreview)
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .accessibilityHint("Opens the selected quest preview without scheduling an alarm.")
    }

    private var previewButtonTitle: String {
        switch missionKind {
        case .objectHunt: "Preview Object Hunt"
        case .makeBed: "Preview Make the Bed"
        case .handstand: "Preview Handstand"
        }
    }

    private var previewButtonSymbol: String {
        switch missionKind {
        case .handstand: "video.fill"
        case .objectHunt, .makeBed: "camera.fill"
        }
    }

    private var canPreview: Bool {
        missionKind != .objectHunt || previewTarget != nil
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
                        missionIntroduction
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
            .safeAreaInset(edge: .bottom, spacing: 0) {
                doneButton
            }
        }
    }

    private var missionIntroduction: some View {
        HomeCard(padding: 20) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "camera.viewfinder")
                    .font(KoalaTypography.system(size: 22, weight: .heavy))
                    .foregroundStyle(KoalaTheme.teal)
                    .frame(width: 50, height: 50)
                    .background(KoalaTheme.teal.opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 5) {
                    Text("Select your objects")
                        .font(KoalaTypography.system(size: 19, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                    Text("Choose the objects Koala can ask you to find each morning.")
                        .font(KoalaTypography.system(size: 13, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
        }
        .environment(\.colorScheme, .light)
        .accessibilitySortPriority(4)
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
        .accessibilityHint("Toggles this object in the random quest pool.")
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

enum WakeAlarmMissionKind: String, CaseIterable, Identifiable {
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
    var missionKind: WakeAlarmMissionKind
    var objectHuntTargets: Set<ObjectHuntTarget>
    var isSleepTrackingEnabled: Bool

    init(alarm: WakeAlarm?, now: Date, calendar: Calendar) {
        let defaultWakeDate = Self.defaultWakeDate(after: now, calendar: calendar)

        label = alarm?.label ?? "Morning alarm"
        isEnabled = alarm?.isEnabled ?? true
        oneTimeDate = defaultWakeDate
        repeatingTime = defaultWakeDate
        weekdays = Set(AlarmWeekday.allCases)
        soundID = alarm?.sound.soundID ?? AlarmSoundID(AlarmSound.defaultID)
        missionKind = .objectHunt
        objectHuntTargets = Set(ObjectHuntTarget.objectHuntCases)
        isSleepTrackingEnabled = alarm?.isSleepTrackingEnabled ?? false

        guard let alarm else {
            scheduleKind = .repeating
            return
        }

        switch alarm.wakeMission {
        case let .objectHunt(configuration):
            missionKind = .objectHunt
            objectHuntTargets = configuration.targetPool
        case .makeBed:
            missionKind = .makeBed
        case .handstand:
            missionKind = .handstand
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

        let wakeMission: WakeMissionSelection
        switch missionKind {
        case .objectHunt:
            guard let configuration = try? ObjectHuntConfiguration(
                targetPool: objectHuntTargets
            ) else {
                return nil
            }
            wakeMission = .objectHunt(configuration)
        case .makeBed:
            wakeMission = .makeBed
        case .handstand:
            wakeMission = .handstand(.provisionalDefault)
        }

        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        return WakeAlarm(
            id: id,
            label: trimmedLabel.isEmpty ? "Wake up" : trimmedLabel,
            isEnabled: isEnabled,
            schedule: schedule,
            sound: AlarmSoundSelection(soundID: soundID),
            wakeMission: wakeMission,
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

private struct WakeAlarmEditorCard<Content: View>: View {
    let title: String
    let symbol: String
    let tint: Color
    let content: Content

    init(
        title: String,
        symbol: String,
        tint: Color,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.symbol = symbol
        self.tint = tint
        self.content = content()
    }

    var body: some View {
        HomeCard(padding: 20) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 9) {
                    Image(systemName: symbol)
                        .font(KoalaTypography.system(size: 14, weight: .heavy))
                        .foregroundStyle(tint)
                        .frame(width: 30, height: 30)
                        .background(tint.opacity(0.14), in: Circle())
                    Text(title)
                        .font(KoalaTypography.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                }

                content
            }
        }
        .environment(\.colorScheme, .light)
    }
}

private struct WakeAlarmChoiceRow: View {
    let title: String
    let value: String
    let detail: String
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
                Text(detail)
                    .font(KoalaTypography.system(size: 12, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
            }

            Spacer(minLength: 8)

            Image(systemName: "chevron.right")
                .font(KoalaTypography.system(size: 13, weight: .heavy))
                .foregroundStyle(KoalaTheme.inkMuted)
        }
        .contentShape(Rectangle())
    }
}
