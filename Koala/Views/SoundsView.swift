import SwiftUI

struct SoundsView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var sleepSoundPlayer: SleepSoundPlayer
    @State private var timerMinutes = 45.0

    private var isSelectedSoundPlaying: Bool {
        sleepSoundPlayer.isPlaying && sleepSoundPlayer.currentSoundID == store.selectedSoundID
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    KoalaHeader(
                        eyebrow: "Sounds",
                        title: "Sleep sounds",
                        subtitle: "Pick a quiet soundscape for the sleep timer. Koala generates these sounds on device.",
                        symbol: "speaker.wave.2.fill"
                    )

                    playerPanel

                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle("Library")
                        ForEach(KoalaSeedData.soundscapes) { soundscape in
                            SoundscapeRow(
                                soundscape: soundscape,
                                isSelected: soundscape.id == store.selectedSoundID,
                                isLocked: false
                            ) {
                                store.selectSound(soundscape)
                                timerMinutes = max(15, Double(soundscape.minutes))
                                if sleepSoundPlayer.isPlaying {
                                    sleepSoundPlayer.play(soundscape, durationMinutes: timerMinutes)
                                }
                            }
                        }
                    }
                }
                .padding(20)
                .padding(.bottom, 24)
            }
            .background(KoalaTheme.background.ignoresSafeArea())
            .navigationTitle("Sounds")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var playerPanel: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 16) {
                Image(systemName: store.selectedSound.symbol)
                    .font(KoalaTypography.style(.title))
                    .foregroundStyle(store.selectedSound.tint)
                    .frame(width: 64, height: 64)
                    .background(store.selectedSound.tint.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 5) {
                    Text(store.selectedSound.title)
                        .font(KoalaTypography.style(.title2, weight: .bold))
                        .foregroundStyle(KoalaTheme.primaryText)
                    Text(store.selectedSound.detail)
                        .font(KoalaTypography.style(.callout))
                        .foregroundStyle(KoalaTheme.secondaryText)
                }
                Spacer()
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Sleep timer")
                    Spacer()
                    Text("\(Int(timerMinutes))m")
                        .foregroundStyle(KoalaTheme.teal)
                }
                .font(KoalaTypography.style(.subheadline, weight: .semibold))
                .foregroundStyle(KoalaTheme.primaryText)
                Slider(value: $timerMinutes, in: 15...120, step: 5)
                    .tint(KoalaTheme.teal)
            }

            Button {
                if isSelectedSoundPlaying {
                    sleepSoundPlayer.stop()
                } else {
                    sleepSoundPlayer.play(store.selectedSound, durationMinutes: timerMinutes)
                }
            } label: {
                Label(isSelectedSoundPlaying ? "Pause timer" : "Start timer", systemImage: isSelectedSoundPlaying ? "pause.fill" : "play.fill")
                    .font(KoalaTypography.style(.headline))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(isSelectedSoundPlaying ? KoalaTheme.amber : KoalaTheme.teal)
            .disabled(store.selectedSoundID == KoalaSeedData.noSoundscapeID)

            if let message = sleepSoundPlayer.errorMessage {
                Text(message)
                    .font(KoalaTypography.style(.footnote))
                    .foregroundStyle(KoalaTheme.amber)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .koalaPanel()
    }
}

private struct SoundscapeRow: View {
    let soundscape: Soundscape
    let isSelected: Bool
    let isLocked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: soundscape.symbol)
                    .font(KoalaTypography.style(.headline))
                    .foregroundStyle(soundscape.tint)
                    .frame(width: 42, height: 42)
                    .background(soundscape.tint.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text(soundscape.title)
                        .font(KoalaTypography.style(.headline))
                        .foregroundStyle(KoalaTheme.primaryText)
                    Text(soundscape.detail)
                        .font(KoalaTypography.style(.subheadline))
                        .foregroundStyle(KoalaTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Image(systemName: isLocked ? "lock.fill" : isSelected ? "checkmark.circle.fill" : "circle")
                    .font(KoalaTypography.style(.title3, weight: .semibold))
                    .foregroundStyle(isLocked ? KoalaTheme.amber : isSelected ? KoalaTheme.moss : KoalaTheme.mutedText)
            }
            .padding(16)
            .koalaPanel(radius: 18)
        }
        .buttonStyle(.plain)
    }
}
