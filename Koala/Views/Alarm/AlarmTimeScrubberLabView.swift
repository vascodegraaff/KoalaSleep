import SwiftUI
import UIKit

/// An isolated interaction prototype for the alarm-time scrubber.
///
/// Launch the Debug build with `-KOALA_ALARM_TIME_SCRUBBER_LAB` to open this
/// screen directly. It intentionally does not read or write the production
/// alarm store.
struct AlarmTimeScrubberLabView: View {
    @State private var wakeMinutes = 7 * 60
    @State private var isPickerPresented = false
    @State private var lastConfirmedMinutes = 7 * 60

    var body: some View {
        NavigationStack {
            ZStack {
                KoalaTheme.nightSheetGradient
                    .ignoresSafeArea()

                VStack(spacing: 18) {
                    prototypeNotice
                    alarmCard
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
            }
            .navigationTitle("Alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
        .task {
            guard !isPickerPresented else { return }
            await Task.yield()
            isPickerPresented = true
        }
        .sheet(isPresented: $isPickerPresented) {
            AlarmTimeScrubberSheet(
                minutes: $wakeMinutes,
                onDone: {
                    lastConfirmedMinutes = wakeMinutes
                    isPickerPresented = false
                }
            )
            .presentationDetents([.height(326)])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(30)
            .presentationBackground(Color.white)
            .presentationContentInteraction(.resizes)
            .preferredColorScheme(.light)
        }
    }

    private var prototypeNotice: some View {
        Label("Temporary interaction test", systemImage: "hammer.fill")
            .font(KoalaTypography.textStyle(.label))
            .foregroundStyle(.white.opacity(0.76))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var alarmCard: some View {
        VStack(spacing: 0) {
            VStack(spacing: 4) {
                Text("Wake-up time")
                    .font(KoalaTypography.textStyle(.supporting))
                    .foregroundStyle(KoalaTheme.inkSub)

                Text(AlarmTimeScrubberFormat.displayTime(minutes: lastConfirmedMinutes))
                    .font(KoalaTypography.system(size: 52, weight: .semibold))
                    .foregroundStyle(KoalaTheme.ink)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .accessibilityLabel(
                        AlarmTimeScrubberFormat.accessibilityTime(minutes: lastConfirmedMinutes)
                    )
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 26)

            Divider()

            VStack(spacing: 0) {
                alarmDetailRow(title: "Repeat", value: "Every day", icon: "calendar")
                Divider().padding(.leading, 44)
                alarmDetailRow(title: "Morning Quest", value: "Object Hunt", icon: "sun.max.fill")
            }

            Button {
                wakeMinutes = lastConfirmedMinutes
                isPickerPresented = true
            } label: {
                Text("Change wake-up time")
                    .font(KoalaTypography.textStyle(.control))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(KoalaTheme.iris, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(16)
            .accessibilityIdentifier("alarm-time-lab.open-picker")
        }
        .background(Color.white, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Color.black.opacity(0.22), radius: 24, y: 12)
    }

    private func alarmDetailRow(title: String, value: String, icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(KoalaTypography.symbol(size: 17, weight: .semibold))
                .foregroundStyle(KoalaTheme.iris)
                .frame(width: 32, height: 32)
                .background(KoalaTheme.iris.opacity(0.11), in: Circle())

            Text(title)
                .font(KoalaTypography.textStyle(.bodyEmphasis))
                .foregroundStyle(KoalaTheme.ink)

            Spacer()

            Text(value)
                .font(KoalaTypography.textStyle(.supporting))
                .foregroundStyle(KoalaTheme.inkSub)
        }
        .padding(.horizontal, 16)
        .frame(height: 58)
    }
}

private struct AlarmTimeScrubberSheet: View {
    @Binding var minutes: Int
    let onDone: () -> Void

    @GestureState private var dragTranslation: CGFloat = 0
    @State private var dragOriginStep: Int?
    @State private var snappedDragSteps = 0
    @State private var haptics = AlarmTimeScrubberHaptics()

    private let minutesPerStep = 5
    private let stepsPerDay = 24 * 12
    private let tickSpacing: CGFloat = 11

    private var selectedStep: Int {
        minutes / minutesPerStep
    }

    private var rulerResidualOffset: CGFloat {
        dragTranslation + CGFloat(snappedDragSteps) * tickSpacing
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("Wake-up time")
                .font(KoalaTypography.textStyle(.label))
                .foregroundStyle(KoalaTheme.inkSub)
                .padding(.top, 10)

            Text(AlarmTimeScrubberFormat.displayTime(minutes: minutes))
                .font(KoalaTypography.system(size: 47, weight: .semibold))
                .foregroundStyle(KoalaTheme.ink)
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: false))
                .animation(.snappy(duration: 0.16), value: minutes)
                .padding(.top, 3)
                .accessibilityLabel(AlarmTimeScrubberFormat.accessibilityTime(minutes: minutes))

            AlarmTimeRuler(
                selectedStep: selectedStep,
                residualOffset: rulerResidualOffset,
                tickSpacing: tickSpacing
            )
            .frame(height: 72)
            .contentShape(Rectangle())
            .gesture(scrubGesture)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Wake-up time")
            .accessibilityValue(AlarmTimeScrubberFormat.accessibilityTime(minutes: minutes))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    select(step: selectedStep + 1, playHaptic: true)
                case .decrement:
                    select(step: selectedStep - 1, playHaptic: true)
                @unknown default:
                    break
                }
            }

            Spacer(minLength: 10)

            Button {
                haptics.committed()
                onDone()
            } label: {
                Text("Done")
                    .font(KoalaTypography.textStyle(.control))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(KoalaTheme.iris, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("alarm-time-lab.done")
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 10)
        .background(Color.white)
        .onAppear {
            haptics.prepare()
        }
    }

    private var scrubGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($dragTranslation) { value, state, _ in
                state = value.translation.width
            }
            .onChanged { value in
                let origin = dragOriginStep ?? selectedStep
                if dragOriginStep == nil {
                    dragOriginStep = origin
                    haptics.prepare()
                }

                let stepDelta = Int((-value.translation.width / tickSpacing).rounded())
                guard stepDelta != snappedDragSteps else { return }

                snappedDragSteps = stepDelta
                select(step: origin + stepDelta, playHaptic: true)
            }
            .onEnded { _ in
                dragOriginStep = nil
                snappedDragSteps = 0
                haptics.prepare()
            }
    }

    private func select(step: Int, playHaptic: Bool) {
        let normalizedStep = ((step % stepsPerDay) + stepsPerDay) % stepsPerDay
        guard normalizedStep != selectedStep else { return }

        minutes = normalizedStep * minutesPerStep
        if playHaptic {
            haptics.changed(isHour: normalizedStep.isMultiple(of: 12))
        }
    }
}

private struct AlarmTimeRuler: View {
    let selectedStep: Int
    let residualOffset: CGFloat
    let tickSpacing: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let centerX = proxy.size.width / 2

            ZStack {
                ForEach(-24...24, id: \.self) { relativeStep in
                    let absoluteStep = normalized(selectedStep + relativeStep)
                    let isHour = absoluteStep.isMultiple(of: 12)
                    let isQuarterHour = absoluteStep.isMultiple(of: 3)

                    Capsule()
                        .fill(KoalaTheme.ink.opacity(isHour ? 0.26 : 0.12))
                        .frame(
                            width: isHour ? 2 : 1.5,
                            height: isHour ? 24 : (isQuarterHour ? 17 : 11)
                        )
                        .position(
                            x: centerX + CGFloat(relativeStep) * tickSpacing + residualOffset,
                            y: proxy.size.height / 2
                        )
                }

                Capsule()
                    .fill(KoalaTheme.iris)
                    .frame(width: 3, height: 38)
                    .shadow(color: KoalaTheme.iris.opacity(0.22), radius: 4)
                    .position(x: centerX, y: proxy.size.height / 2)
            }
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .white, location: 0.16),
                        .init(color: .white, location: 0.84),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
        }
    }

    private func normalized(_ step: Int) -> Int {
        let stepsPerDay = 24 * 12
        return ((step % stepsPerDay) + stepsPerDay) % stepsPerDay
    }
}

@MainActor
private final class AlarmTimeScrubberHaptics {
    private let selection = UISelectionFeedbackGenerator()
    private let hourImpact = UIImpactFeedbackGenerator(style: .light)
    private let commit = UINotificationFeedbackGenerator()

    func prepare() {
        selection.prepare()
        hourImpact.prepare()
        commit.prepare()
    }

    func changed(isHour: Bool) {
        if isHour {
            hourImpact.impactOccurred(intensity: 0.82)
            hourImpact.prepare()
        } else {
            selection.selectionChanged()
            selection.prepare()
        }
    }

    func committed() {
        commit.notificationOccurred(.success)
        commit.prepare()
    }
}

private enum AlarmTimeScrubberFormat {
    static func displayTime(minutes: Int) -> String {
        let normalizedMinutes = ((minutes % (24 * 60)) + (24 * 60)) % (24 * 60)
        let hour24 = normalizedMinutes / 60
        let minute = normalizedMinutes % 60
        let hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12
        let period = hour24 < 12 ? "am" : "pm"
        return String(format: "%02d:%02d %@", hour12, minute, period)
    }

    static func accessibilityTime(minutes: Int) -> String {
        let normalizedMinutes = ((minutes % (24 * 60)) + (24 * 60)) % (24 * 60)
        let hour24 = normalizedMinutes / 60
        let minute = normalizedMinutes % 60
        let hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12
        let period = hour24 < 12 ? "AM" : "PM"
        return String(format: "%d:%02d %@", hour12, minute, period)
    }
}

#Preview("Alarm time scrubber lab") {
    AlarmTimeScrubberLabView()
        .environment(\.font, KoalaTypography.style(.body))
}
