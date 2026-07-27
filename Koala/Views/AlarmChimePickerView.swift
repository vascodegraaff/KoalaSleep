import SwiftUI

/// A reusable alarm-chime selector with selection and preview combined into one action.
///
/// Tapping a row selects that chime and immediately previews it. Tapping the currently
/// playing row stops the preview without clearing the selection.
struct AlarmChimePickerView: View {
    @Binding private var selection: String
    private let showsIntroduction: Bool
    private let showsPlaybackNotice: Bool

    @StateObject private var previewPlayer = AlarmPlayer()
    @State private var previewingSoundID: String?
    @State private var previewStopTask: Task<Void, Never>?
    @State private var previewFailed = false

    init(
        selection: Binding<String>,
        showsIntroduction: Bool = true,
        showsPlaybackNotice: Bool = true
    ) {
        _selection = selection
        self.showsIntroduction = showsIntroduction
        self.showsPlaybackNotice = showsPlaybackNotice
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if showsIntroduction {
                introduction
            }

            VStack(spacing: 10) {
                ForEach(AlarmSound.options) { sound in
                    soundRow(sound)
                }
            }

            if showsPlaybackNotice {
                playbackNotice
            }

            if previewFailed {
                Label("Preview unavailable. Check your audio output and try again.", systemImage: "exclamationmark.triangle.fill")
                    .font(KoalaTypography.system(size: 13, weight: .semibold))
                    .foregroundStyle(KoalaTheme.amber)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("alarm-chime.preview-error")
            }
        }
        .onDisappear(perform: stopPreview)
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Alarm chime")
                .font(KoalaTypography.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(KoalaTheme.primaryText)

            Text("Tap a sound to select it and hear a preview.")
                .font(KoalaTypography.system(size: 14, weight: .semibold))
                .foregroundStyle(KoalaTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func soundRow(_ sound: AlarmSound) -> some View {
        let isSelected = AlarmSound.option(for: selection).id == sound.id
        let isPreviewing = previewingSoundID == sound.id

        return Button {
            selectAndPreview(sound)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: sound.symbol)
                    .font(KoalaTypography.system(size: 17, weight: .heavy))
                    .foregroundStyle(sound.tint)
                    .frame(width: 40, height: 40)
                    .background(sound.tint.opacity(0.15), in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(sound.title)
                        .font(KoalaTypography.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)

                    Text(sound.detail)
                        .font(KoalaTypography.system(size: 12, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                Image(systemName: trailingSymbol(isSelected: isSelected, isPreviewing: isPreviewing))
                    .font(KoalaTypography.system(size: 23, weight: .semibold))
                    .foregroundStyle(
                        isPreviewing
                            ? sound.tint
                            : (isSelected ? KoalaTheme.goodGreen : sound.tint.opacity(0.72))
                    )
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(12)
            .contentShape(Rectangle())
            .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(isSelected ? sound.tint.opacity(0.55) : Color.clear, lineWidth: 2)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(sound.title). \(sound.detail)")
        .accessibilityValue(
            isPreviewing
                ? "Selected, preview playing"
                : (isSelected ? "Selected" : "Not selected")
        )
        .accessibilityHint(
            isPreviewing
                ? "Stops this preview and keeps the chime selected."
                : "Selects this chime and plays a preview."
        )
        .accessibilityIdentifier("alarm-chime.\(sound.id).select")
        .environment(\.colorScheme, .light)
    }

    private var playbackNotice: some View {
        Label {
            Text("Koala’s in-app alarm and previews can play while Silent Mode is on. Media volume and the current audio output, including connected headphones, still affect playback.")
        } icon: {
            Image(systemName: "speaker.wave.2.fill")
                .foregroundStyle(KoalaTheme.teal)
        }
        .font(KoalaTypography.system(size: 13, weight: .semibold))
        .foregroundStyle(KoalaTheme.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 4)
        .accessibilityIdentifier("alarm-chime.playback-notice")
    }

    private func trailingSymbol(isSelected: Bool, isPreviewing: Bool) -> String {
        if isPreviewing {
            return "stop.circle.fill"
        }
        return isSelected ? "checkmark.circle.fill" : "play.circle.fill"
    }

    private func selectAndPreview(_ sound: AlarmSound) {
        previewFailed = false

        if previewingSoundID == sound.id {
            stopPreview()
            return
        }

        stopPreview()
        selection = sound.id
        previewPlayer.preview(sound: sound)

        guard previewPlayer.isRinging else {
            previewFailed = true
            return
        }

        previewingSoundID = sound.id
        Haptics.impact(.light)

        let previewNanoseconds = previewDurationNanoseconds(for: sound)
        previewStopTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: previewNanoseconds)
            guard !Task.isCancelled, previewingSoundID == sound.id else { return }
            previewStopTask = nil
            previewingSoundID = nil
            previewPlayer.stop()
        }
    }

    private func stopPreview() {
        previewStopTask?.cancel()
        previewStopTask = nil
        previewingSoundID = nil
        previewPlayer.stop()
    }

    /// Matches the synthesized one-shot lengths in `AlarmToneGenerator`.
    private func previewDurationNanoseconds(for sound: AlarmSound) -> UInt64 {
        let duration: Double
        switch sound.id {
        case "classic-beep":
            duration = 2.5
        case "deep-pulse":
            duration = 3.35
        default:
            duration = 4.15
        }
        return UInt64((duration + 0.1) * 1_000_000_000)
    }
}

private struct AlarmChimePickerPreview: View {
    @State private var selection = AlarmSound.defaultID

    var body: some View {
        ScrollView {
            AlarmChimePickerView(selection: $selection)
                .padding(16)
        }
        .background(KoalaTheme.appCanvas)
    }
}

#Preview("Alarm chimes") {
    AlarmChimePickerPreview()
}
