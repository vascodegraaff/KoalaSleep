import Foundation
import SwiftUI

/// A self-contained onboarding summary that explains how the person's setup
/// choices became a practical starting plan.
///
/// Inputs are display-ready strings from the existing onboarding state. The view
/// does not infer health outcomes, calculate recommendations, or mutate the plan.
struct PersonalizedPlanStoryView: View {
    let mascotName: String
    let selectedGoal: String
    let eveningPatterns: [String]
    let bedtime: String
    let wakeTime: String
    let firstHabit: String
    let wakeQuest: String
    let continueTitle: String
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title) private var mascotSize: CGFloat = 126
    @State private var hasAppeared = false

    var body: some View {
        OnboardingVerticalFit {
            VStack(spacing: 22) {
                header
                nativeStoryGraphic
                koalaMessage
                answersCard
                startingPlanCard
                reassurance
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 22)
            .padding(.top, 24)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity)
        }
        .background(background)
        .safeAreaInset(edge: .bottom) {
            primaryAction
        }
        .onAppear(perform: reveal)
        .onChange(of: reduceMotion) { _, _ in
            reveal()
        }
    }

    private var header: some View {
        VStack(spacing: 9) {
            Text("YOUR PLAN STORY")
                .font(KoalaTypography.style(.caption, weight: .black))
                .tracking(1.35)
                .foregroundStyle(KoalaTheme.iris)

            Text("Here’s what \(displayMascotName) heard")
                .font(KoalaTypography.system(.largeTitle, design: .rounded, weight: .heavy))
                .tracking(-0.5)
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text("Your answers shaped one realistic place to start—not a perfect-sleep promise.")
                .font(KoalaTypography.style(.title3, weight: .medium))
                .foregroundStyle(KoalaTheme.inkSub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    /// Native fallback for the bespoke `PersonalizedPlanStory` asset. It remains
    /// claim-free because the selected values are always rendered as live text.
    private var nativeStoryGraphic: some View {
        ZStack {
            Circle()
                .fill(KoalaTheme.iris.opacity(0.10))
                .frame(width: mascotSize + 78, height: mascotSize + 78)
                .scaleEffect(hasAppeared ? 1 : 0.92)

            Circle()
                .stroke(KoalaTheme.teal.opacity(0.28), lineWidth: 2)
                .frame(width: mascotSize + 48, height: mascotSize + 48)

            Image("KoalaCharacterSitting")
                .resizable()
                .scaledToFit()
                .frame(width: mascotSize, height: mascotSize)
                .offset(y: hasAppeared || reduceMotion ? 0 : 7)

            storyToken(symbol: "moon.stars.fill", tint: KoalaTheme.lavender)
                .offset(x: -(mascotSize * 0.70), y: -(mascotSize * 0.47))

            storyToken(symbol: "sparkles", tint: KoalaTheme.goodGreen)
                .offset(x: mascotSize * 0.72, y: -(mascotSize * 0.42))

            storyToken(symbol: "waveform", tint: KoalaTheme.sky)
                .offset(x: -(mascotSize * 0.69), y: mascotSize * 0.50)

            storyToken(symbol: "camera.viewfinder", tint: KoalaTheme.coral)
                .offset(x: mascotSize * 0.72, y: mascotSize * 0.47)
        }
        .frame(maxWidth: .infinity, minHeight: mascotSize + 112, alignment: .center)
        .accessibilityHidden(true)
    }

    private var koalaMessage: some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: "quote.opening")
                .font(KoalaTypography.style(.headline, weight: .bold))
                .foregroundStyle(KoalaTheme.iris)
                .accessibilityHidden(true)

            Text("“We’ll start with \(firstHabit). Then we’ll learn from each night together.”")
                .font(KoalaTypography.style(.headline, weight: .semibold))
                .foregroundStyle(KoalaTheme.ink)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(18)
        .background(Color.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.95), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(displayMascotName) says, We’ll start with \(firstHabit). Then we’ll learn from each night together."
        )
    }

    private var answersCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            answerSection(
                symbol: "scope",
                eyebrow: "WHAT MATTERS",
                title: selectedGoal,
                detail: "This sets the direction for your starting plan.",
                tint: KoalaTheme.iris
            )

            Divider()

            answerSection(
                symbol: "moon.haze.fill",
                eyebrow: "WHAT EVENINGS LOOK LIKE",
                title: eveningPatternSummary,
                detail: eveningPatternDetail,
                tint: KoalaTheme.lavender
            )
        }
        .padding(20)
        .background(Color.white.opacity(0.90), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Color.white, lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.07), radius: 18, y: 10)
    }

    private var startingPlanCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("HOW THAT SHAPES YOUR START")
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .tracking(1.0)
                    .foregroundStyle(KoalaTheme.goodGreen)

                Text("A plan built from the choices you made")
                    .font(KoalaTypography.style(.title3, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 0) {
                planRow(
                    symbol: "clock.fill",
                    title: "Sleep window",
                    value: "\(bedtime) – \(wakeTime)",
                    detail: "The times you chose",
                    tint: KoalaTheme.sky
                )
                planDivider
                planRow(
                    symbol: "checkmark.circle.fill",
                    title: "First habit",
                    value: firstHabit,
                    detail: eveningPatterns.isEmpty
                        ? "A simple place to begin"
                        : "Matched to your evening patterns",
                    tint: KoalaTheme.goodGreen
                )
                planDivider
                planRow(
                    symbol: "camera.viewfinder",
                    title: "Wake-up quest",
                    value: wakeQuest,
                    detail: "Your selected morning action",
                    tint: KoalaTheme.coral
                )
            }
            .background(KoalaTheme.iris.opacity(0.045), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .padding(20)
        .background(Color.white.opacity(0.90), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Color.white, lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.07), radius: 18, y: 10)
    }

    private var reassurance: some View {
        Label(
            "This is a starting plan. You can adjust it as you learn what feels workable.",
            systemImage: "heart.fill"
        )
        .font(KoalaTypography.style(.subheadline, weight: .semibold))
        .foregroundStyle(KoalaTheme.inkSub)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .symbolRenderingMode(.hierarchical)
    }

    private var primaryAction: some View {
        Button(action: onContinue) {
            HStack(spacing: 10) {
                Text(continueTitle)
                    .font(KoalaTypography.style(.headline, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)

                Spacer()

                Image(systemName: "arrow.right")
                    .font(KoalaTypography.style(.headline, weight: .black))
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .foregroundStyle(.white)
            .padding(.leading, 22)
            .padding(.trailing, 10)
            .padding(.vertical, 9)
            .background(KoalaTheme.ink, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("onboarding.personalized-plan-story.continue")
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
    }

    private var background: some View {
        LinearGradient(
            colors: [
                KoalaTheme.gamifiedCanvas,
                KoalaTheme.teal.opacity(0.15),
                KoalaTheme.iris.opacity(0.09),
                KoalaTheme.gamifiedCanvas
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }

    private var displayMascotName: String {
        let trimmed = mascotName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Kobi" : trimmed
    }

    private var eveningPatternSummary: String {
        guard !eveningPatterns.isEmpty else {
            return "No single barrier selected"
        }
        return joinedList(eveningPatterns)
    }

    private var eveningPatternDetail: String {
        if eveningPatterns.isEmpty {
            return "Your plan starts with the schedule and preferences you chose."
        }
        return "\(firstHabit) is the first small action matched to these patterns."
    }

    private var planDivider: some View {
        Divider()
            .padding(.leading, 56)
    }

    private func storyToken(symbol: String, tint: Color) -> some View {
        Image(systemName: symbol)
            .font(KoalaTypography.style(.headline, weight: .bold))
            .foregroundStyle(tint)
            .frame(width: 43, height: 43)
            .background(Color.white.opacity(0.95), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: tint.opacity(0.18), radius: 8, y: 4)
            .opacity(hasAppeared ? 1 : 0)
            .scaleEffect(hasAppeared ? 1 : 0.72)
    }

    private func answerSection(
        symbol: String,
        eyebrow: String,
        title: String,
        detail: String,
        tint: Color
    ) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.headline, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 42, height: 42)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(eyebrow)
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .tracking(0.8)
                    .foregroundStyle(tint)

                Text(title)
                    .font(KoalaTypography.style(.headline, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text(detail)
                    .font(KoalaTypography.style(.subheadline))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func planRow(
        symbol: String,
        title: String,
        value: String,
        detail: String,
        tint: Color
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.subheadline, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(KoalaTypography.style(.caption, weight: .bold))
                    .foregroundStyle(KoalaTheme.inkSub)

                Text(value)
                    .font(KoalaTypography.style(.headline, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text(detail)
                    .font(KoalaTypography.style(.caption))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .accessibilityElement(children: .combine)
    }

    private func joinedList(_ values: [String]) -> String {
        switch values.count {
        case 0:
            return ""
        case 1:
            return values[0]
        case 2:
            return "\(values[0]) and \(values[1])"
        default:
            return "\(values.dropLast().joined(separator: ", ")), and \(values.last ?? "")"
        }
    }

    private func reveal() {
        if reduceMotion {
            hasAppeared = true
        } else {
            withAnimation(.spring(response: 0.68, dampingFraction: 0.78)) {
                hasAppeared = true
            }
        }
    }
}

#Preview("Personalized plan story") {
    PersonalizedPlanStoryView(
        mascotName: "Kobi",
        selectedGoal: "Make my timing more consistent",
        eveningPatterns: [
            "My bedtime changes night to night",
            "I use my phone in bed"
        ],
        bedtime: "11:30 PM",
        wakeTime: "7:30 AM",
        firstHabit: "Screen-free wind-down",
        wakeQuest: "Object Hunt · Book",
        continueTitle: "Put my plan together",
        onContinue: {}
    )
}
