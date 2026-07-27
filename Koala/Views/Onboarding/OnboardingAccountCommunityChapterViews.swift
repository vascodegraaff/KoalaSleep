import Foundation
import SwiftUI

enum OnboardingAccountProviderChoice: String, CaseIterable, Identifiable, Sendable {
    case apple
    case google

    var id: String { rawValue }

    var title: String {
        switch self {
        case .apple: "Continue with Apple"
        case .google: "Continue with Google"
        }
    }
}

enum OnboardingProfileAvatar: String, CaseIterable, Identifiable, Sendable {
    case moon
    case sunrise
    case leaf
    case spark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .moon: "Moon"
        case .sunrise: "Sunrise"
        case .leaf: "Leaf"
        case .spark: "Spark"
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .moon: "moon.stars.fill"
        case .sunrise: "sunrise.fill"
        case .leaf: "leaf.fill"
        case .spark: "sparkles"
        }
    }

    fileprivate var tint: Color {
        switch self {
        case .moon: KoalaTheme.lavender
        case .sunrise: KoalaTheme.amber
        case .leaf: KoalaTheme.goodGreen
        case .spark: KoalaTheme.sky
        }
    }
}

enum OnboardingCommunityVisibility: String, CaseIterable, Identifiable, Sendable {
    case privateProfile
    case publicProfile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .privateProfile: "Private profile"
        case .publicProfile: "League-visible profile"
        }
    }

    var detail: String {
        switch self {
        case .privateProfile:
            "Only you see your profile. You can still use Koala without joining a league."
        case .publicProfile:
            "League members can see your display name, avatar, weekly Rest XP, and rank."
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .privateProfile: "lock.fill"
        case .publicProfile: "person.2.fill"
        }
    }
}

struct OnboardingLeaguePreviewMember: Identifiable, Equatable, Sendable {
    let id: String
    let displayName: String
    let restXP: Int
    let avatar: OnboardingProfileAvatar
    let isCurrentUser: Bool

    static let deterministicPreview: [Self] = [
        Self(id: "preview-mina", displayName: "Mina", restXP: 170, avatar: .sunrise, isCurrentUser: false),
        Self(id: "preview-theo", displayName: "Theo", restXP: 145, avatar: .leaf, isCurrentUser: false),
        Self(id: "preview-you", displayName: "You", restXP: 120, avatar: .moon, isCurrentUser: true),
        Self(id: "preview-jun", displayName: "Jun", restXP: 105, avatar: .spark, isCurrentUser: false),
        Self(id: "preview-aya", displayName: "Aya", restXP: 80, avatar: .moon, isCurrentUser: false)
    ]
}

struct OnboardingAccountSyncValueView: View {
    let mascotName: String
    let onContinue: () -> Void
    let onNotNow: () -> Void

    var body: some View {
        OnboardingChapterScaffold(
            eyebrow: "OPTIONAL ACCOUNT",
            title: "Keep your plan within reach",
            subtitle: "An account can make it easier to restore your setup and community identity on another device."
        ) {
            OnboardingChapterMascot()

            VStack(spacing: 12) {
                OnboardingChapterFeatureCard(
                    symbol: "arrow.trianglehead.2.clockwise.rotate.90",
                    title: "Restore your setup",
                    detail: "Bring back your selected goal, schedule, and plan preferences.",
                    tint: KoalaTheme.iris
                )
                OnboardingChapterFeatureCard(
                    symbol: "person.crop.circle.badge.checkmark",
                    title: "Keep one community identity",
                    detail: "Use the same display name and avatar if you choose to join a league.",
                    tint: KoalaTheme.teal
                )
                OnboardingChapterFeatureCard(
                    symbol: "waveform.badge.minus",
                    title: "Sleep audio stays off the account",
                    detail: "Recordings remain on this device and are not part of this sync concept.",
                    tint: KoalaTheme.goodGreen
                )
            }

            OnboardingPrototypeDisclosure(
                text: "Account sync is a visual prototype. No account is created until authentication and sync are wired."
            )

            Text("\(cleanMascotName) will be ready wherever your plan is restored.")
                .font(KoalaTypography.style(.subheadline, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
                .multilineTextAlignment(.center)
        } actions: {
            OnboardingChapterPrimaryButton(title: "Choose how to sign in", action: onContinue)
            OnboardingChapterSecondaryButton(title: "Not now", action: onNotNow)
        }
    }

    private var cleanMascotName: String {
        mascotName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Your koala" : mascotName
    }
}

struct OnboardingAccountProviderChoiceView: View {
    @EnvironmentObject private var accountSession: AccountSessionController

    let onAuthenticated: () -> Void

    var body: some View {
        OnboardingChapterScaffold(
            title: "Create an account"
        ) {
            KoalaAccountProviderButtons(
                authenticationMode: .createIfNeeded,
                onAuthenticationSucceeded: onAuthenticated,
                onUITestProviderSelection: uiTestProviderSelection
            )

            if accountSession.isWorking {
                ProgressView("Signing in…")
                    .font(KoalaTypography.style(.footnote, weight: .semibold))
            }

            if let errorMessage = accountSession.errorMessage {
                Text(errorMessage)
                    .font(KoalaTypography.style(.footnote, weight: .semibold))
                    .foregroundStyle(KoalaTheme.amber)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

        } actions: { EmptyView() }
        .onAppear {
            accountSession.clearError()
        }
    }

    private var uiTestProviderSelection: ((AccountProvider) -> Void)? {
        guard AppConfiguration.isUITest else { return nil }
        return { _ in onAuthenticated() }
    }
}

struct OnboardingProfileIdentityView: View {
    @Binding var displayName: String

    let onContinue: () -> Void

    var body: some View {
        OnboardingChapterScaffold(
            title: "What’s your first name?"
        ) {
            Text(profileInitial)
                .font(KoalaTypography.system(size: 54, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 108, height: 108)
                .background(
                    LinearGradient(
                        colors: [KoalaTheme.iris, KoalaTheme.teal],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: Circle()
                )
                .shadow(color: KoalaTheme.iris.opacity(0.24), radius: 20, y: 10)
                .accessibilityLabel("\(normalizedDisplayName) avatar")

            VStack(alignment: .leading, spacing: 10) {
                TextField("First name", text: $displayName)
                    .font(KoalaTypography.style(.title3, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .padding(16)
                    .background(Color.white.opacity(0.94), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(KoalaTheme.iris.opacity(0.24), lineWidth: 1.5)
                    }
                    .accessibilityHint("Enter up to 20 characters.")
                    .onChange(of: displayName) { _, value in
                        if value.count > 20 {
                            displayName = String(value.prefix(20))
                        }
                    }
            }
        } actions: {
            OnboardingChapterPrimaryButton(
                title: "Continue",
                isDisabled: displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                action: onContinue
            )
        }
    }

    private var normalizedDisplayName: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Your name" : trimmed
    }

    private var profileInitial: String {
        guard let first = displayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .first
        else {
            return "?"
        }
        return String(first).uppercased()
    }
}

struct OnboardingAccountPrivacyView: View {
    let displayName: String
    let onContinue: () -> Void

    var body: some View {
        OnboardingChapterScaffold(
            eyebrow: "PRIVACY FIRST",
            title: "Your sleep stays yours",
            subtitle: "A community profile should share only the small identity and progress details you choose."
        ) {
            OnboardingChapterProfilePreview(
                displayName: displayName,
                avatar: .moon,
                supportingText: "Example league identity"
            )

            VStack(spacing: 12) {
                OnboardingPrivacyBoundaryRow(
                    title: "League-visible if you opt in",
                    detail: "Display name, avatar, weekly Rest XP, and league rank.",
                    symbol: "person.2.fill",
                    tint: KoalaTheme.iris
                )
                OnboardingPrivacyBoundaryRow(
                    title: "Always private",
                    detail: "Bedtimes, wake times, sleep ratings, notes, and estimated sleep patterns.",
                    symbol: "lock.fill",
                    tint: KoalaTheme.teal
                )
                OnboardingPrivacyBoundaryRow(
                    title: "Device-only",
                    detail: "Sleep audio recordings are not part of the community profile.",
                    symbol: "iphone",
                    tint: KoalaTheme.goodGreen
                )
            }

            OnboardingPrototypeDisclosure(
                text: "Production account sync and community APIs must enforce these boundaries before this chapter can ship."
            )
        } actions: {
            OnboardingChapterPrimaryButton(title: "I understand", action: onContinue)
        }
    }
}

struct OnboardingLeagueIntroductionView: View {
    let onExploreLeague: () -> Void
    let onNotNow: () -> Void

    var body: some View {
        OnboardingChapterScaffold(
            eyebrow: "WEEKLY LEADERBOARD",
            title: "Join the Weekly Leaderboard",
            subtitle: "Climb the league and get better sleep consistency."
        ) {
            OnboardingChapterMascot()

            VStack(spacing: 12) {
                OnboardingChapterFeatureCard(
                    symbol: "checkmark.seal.fill",
                    title: "Consistency earns Rest XP",
                    detail: "Complete your sleep routine, wake quest, and morning check-in to climb.",
                    tint: KoalaTheme.iris
                )
                OnboardingChapterFeatureCard(
                    symbol: "trophy.fill",
                    title: "Climb your weekly league",
                    detail: "Your rank updates as your consistent actions add up.",
                    tint: KoalaTheme.teal
                )
                OnboardingChapterFeatureCard(
                    symbol: "lock.shield.fill",
                    title: "Your sleep stays private",
                    detail: "Only your name, Rest XP, and rank appear on the leaderboard.",
                    tint: KoalaTheme.goodGreen
                )
            }
        } actions: {
            OnboardingChapterPrimaryButton(title: "Join the Weekly Leaderboard", action: onExploreLeague)
            OnboardingChapterSecondaryButton(title: "Not now", action: onNotNow)
        }
    }
}

struct OnboardingRestXPRulesView: View {
    let promotionRank: Int
    let onContinue: () -> Void

    var body: some View {
        OnboardingChapterScaffold(
            eyebrow: "WEEKLY RULES",
            title: "How Rest XP works",
            subtitle: "Complete useful actions, earn XP once, and watch your weekly total grow."
        ) {
            VStack(spacing: 10) {
                xpRule(
                    symbol: "moon.stars.fill",
                    title: "Track a sleep session",
                    value: XPRewardKind.sleepTracking.xpValue
                )
                xpRule(
                    symbol: "sunrise.fill",
                    title: "Complete a wake mission",
                    value: XPRewardKind.wakeMission.xpValue
                )
                xpRule(
                    symbol: "hand.tap.fill",
                    title: "Finish a morning check-in",
                    value: XPRewardKind.morningCheckIn.xpValue
                )
                xpRule(
                    symbol: "checkmark.seal.fill",
                    title: "Complete the full night loop",
                    value: XPRewardKind.completeNightBonus.xpValue
                )
            }

            HStack(spacing: 10) {
                rulePill(
                    value: "\(XPProgressionRules.maximumXPPerDay)",
                    label: "Daily XP cap"
                )
                rulePill(
                    value: "Top \(promotionRank)",
                    label: "Move up"
                )
            }

            OnboardingChapterFeatureCard(
                symbol: "calendar",
                title: "The league reads your weekly XP total",
                detail: "The prototype standings are examples. Production must use the real XP ledger and week boundary.",
                tint: KoalaTheme.sky
            )
        } actions: {
            OnboardingChapterPrimaryButton(title: "Preview my first league", action: onContinue)
        }
    }

    private func xpRule(symbol: String, title: String, value: Int) -> some View {
        HStack(spacing: 13) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.headline, weight: .bold))
                .foregroundStyle(KoalaTheme.iris)
                .frame(width: 42, height: 42)
                .background(KoalaTheme.iris.opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .accessibilityHidden(true)

            Text(title)
                .font(KoalaTypography.style(.headline, weight: .semibold))
                .foregroundStyle(KoalaTheme.ink)

            Spacer(minLength: 8)

            Text("+\(value) XP")
                .font(KoalaTypography.style(.headline, weight: .black))
                .foregroundStyle(KoalaTheme.goodGreen)
        }
        .padding(15)
        .background(Color.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func rulePill(value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(KoalaTypography.style(.title3, weight: .black))
                .foregroundStyle(KoalaTheme.ink)
            Text(label)
                .font(KoalaTypography.style(.caption, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
        }
        .frame(maxWidth: .infinity)
        .padding(14)
        .background(Color.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

struct OnboardingFirstLeaguePreviewView: View {
    let leagueName: String
    let members: [OnboardingLeaguePreviewMember]
    let promotionRank: Int
    let onContinue: () -> Void

    var body: some View {
        OnboardingChapterScaffold(
            eyebrow: "LIVE WEEKLY LEADERBOARD",
            title: "You’re on the leaderboard",
            subtitle: "Build better sleep consistency to earn Rest XP and climb."
        ) {
            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(leagueName)
                            .font(KoalaTypography.style(.title3, weight: .black))
                            .foregroundStyle(KoalaTheme.ink)
                        Text("Live weekly standings")
                            .font(KoalaTypography.style(.caption, weight: .semibold))
                            .foregroundStyle(KoalaTheme.inkSub)
                    }
                    Spacer()
                    Text("TOP \(promotionRank) MOVE UP")
                        .font(KoalaTypography.style(.caption2, weight: .black))
                        .tracking(0.45)
                        .foregroundStyle(KoalaTheme.goodGreen)
                }
                .padding(16)

                Divider()

                ForEach(Array(sortedMembers.enumerated()), id: \.element.id) { index, member in
                    leagueRow(rank: index + 1, member: member)
                    if index < sortedMembers.count - 1 {
                        Divider().padding(.leading, 66)
                    }
                }
            }
            .background(Color.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(Color.white, lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.07), radius: 18, y: 10)

            OnboardingChapterFeatureCard(
                symbol: "arrow.up.right.circle.fill",
                title: "Your next consistent action moves you up",
                detail: "Track tonight, complete your wake quest, and come back tomorrow.",
                tint: KoalaTheme.goodGreen
            )
        } actions: {
            OnboardingChapterPrimaryButton(title: "Continue", action: onContinue)
        }
    }

    private var sortedMembers: [OnboardingLeaguePreviewMember] {
        members.sorted {
            if $0.restXP == $1.restXP {
                return $0.id < $1.id
            }
            return $0.restXP > $1.restXP
        }
    }

    private func leagueRow(rank: Int, member: OnboardingLeaguePreviewMember) -> some View {
        HStack(spacing: 12) {
            Text("\(rank)")
                .font(KoalaTypography.style(.headline, weight: .black))
                .foregroundStyle(rank <= promotionRank ? KoalaTheme.goodGreen : KoalaTheme.inkMuted)
                .frame(width: 24)

            if member.isCurrentUser {
                Text(String(member.displayName.prefix(1)).uppercased())
                    .font(KoalaTypography.style(.subheadline, weight: .black))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(KoalaTheme.iris, in: Circle())
                    .accessibilityHidden(true)
            } else {
                Image(systemName: member.avatar.symbol)
                    .font(KoalaTypography.style(.subheadline, weight: .bold))
                    .foregroundStyle(member.avatar.tint)
                    .frame(width: 38, height: 38)
                    .background(member.avatar.tint.opacity(0.12), in: Circle())
                    .accessibilityHidden(true)
            }

            Text(member.displayName)
                .font(
                    KoalaTypography.style(
                        .headline,
                        weight: member.isCurrentUser ? .black : .semibold
                    )
                )
                .foregroundStyle(KoalaTheme.ink)

            if member.isCurrentUser {
                Text("YOU")
                    .font(KoalaTypography.style(.caption2, weight: .black))
                    .foregroundStyle(KoalaTheme.iris)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(KoalaTheme.iris.opacity(0.11), in: Capsule())
            }

            Spacer()

            Text("\(member.restXP) XP")
                .font(KoalaTypography.style(.subheadline, weight: .bold))
                .foregroundStyle(KoalaTheme.inkSub)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(member.isCurrentUser ? KoalaTheme.iris.opacity(0.055) : Color.clear)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "Rank \(rank), \(member.displayName), \(member.restXP) Rest XP\(member.isCurrentUser ? ", you" : "")"
        )
    }
}

struct OnboardingLeaguePrivacyChoiceView: View {
    @Binding var selection: OnboardingCommunityVisibility

    let onContinue: () -> Void

    var body: some View {
        OnboardingChapterScaffold(
            eyebrow: "YOUR CHOICE",
            title: "Choose your community visibility",
            subtitle: "You can change this later. Sleep details stay private either way."
        ) {
            VStack(spacing: 12) {
                ForEach(OnboardingCommunityVisibility.allCases) { visibility in
                    Button {
                        selection = visibility
                    } label: {
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: visibility.symbol)
                                .font(KoalaTypography.style(.headline, weight: .bold))
                                .foregroundStyle(
                                    visibility == .privateProfile ? KoalaTheme.teal : KoalaTheme.iris
                                )
                                .frame(width: 44, height: 44)
                                .background(
                                    (visibility == .privateProfile ? KoalaTheme.teal : KoalaTheme.iris).opacity(0.12),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )

                            VStack(alignment: .leading, spacing: 5) {
                                Text(visibility.title)
                                    .font(KoalaTypography.style(.headline, weight: .bold))
                                    .foregroundStyle(KoalaTheme.ink)
                                Text(visibility.detail)
                                    .font(KoalaTypography.style(.subheadline))
                                    .foregroundStyle(KoalaTheme.inkSub)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Spacer(minLength: 8)

                            Image(systemName: selection == visibility ? "checkmark.circle.fill" : "circle")
                                .font(KoalaTypography.style(.title3, weight: .bold))
                                .foregroundStyle(selection == visibility ? KoalaTheme.goodGreen : KoalaTheme.inkMuted)
                        }
                        .padding(17)
                        .background(Color.white.opacity(0.91), in: RoundedRectangle(cornerRadius: 21, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 21, style: .continuous)
                                .stroke(
                                    selection == visibility ? KoalaTheme.iris.opacity(0.7) : Color.black.opacity(0.05),
                                    lineWidth: selection == visibility ? 2 : 1
                                )
                        }
                    }
                    .buttonStyle(OnboardingChapterPressStyle())
                    .accessibilityValue(selection == visibility ? "Selected" : "Not selected")
                }
            }

            OnboardingPrivacyBoundaryRow(
                title: "Never shared with a league",
                detail: "Sleep times, ratings, notes, audio, estimated stages, sound patterns, and permission status.",
                symbol: "lock.shield.fill",
                tint: KoalaTheme.teal
            )
        } actions: {
            OnboardingChapterPrimaryButton(
                title: selection == .publicProfile ? "Join with this profile" : "Keep my profile private",
                action: onContinue
            )
        }
    }
}

/// Show only after the parent has successfully joined the league and awarded the
/// passed reward in the real progression ledger.
struct OnboardingLeagueJoinedRewardView: View {
    let mascotName: String
    let leagueName: String
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppeared = false

    var body: some View {
        OnboardingChapterScaffold(
            eyebrow: "LEAGUE JOINED",
            title: "You’re in \(leagueName)",
            subtitle: "Your profile is ready for this week."
        ) {
            ZStack {
                Circle()
                    .fill(KoalaTheme.goodGreen.opacity(0.13))
                    .frame(width: 190, height: 190)
                    .scaleEffect(hasAppeared ? 1 : 0.84)

                Image("KoalaCharacterSitting")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 128, height: 128)
                    .scaleEffect(hasAppeared ? 1 : 0.9)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .accessibilityHidden(true)

            Text("\(cleanMascotName) is ready for your first small win.")
                .font(KoalaTypography.style(.headline, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
                .multilineTextAlignment(.center)
        } actions: {
            OnboardingChapterPrimaryButton(title: "Choose notifications", action: onContinue)
        }
        .onAppear {
            if reduceMotion {
                hasAppeared = true
            } else {
                withAnimation(.spring(response: 0.58, dampingFraction: 0.72)) {
                    hasAppeared = true
                }
            }
        }
    }

    private var cleanMascotName: String {
        let trimmed = mascotName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Your koala" : trimmed
    }
}

struct OnboardingNotificationEducationView: View {
    let bedtime: String
    let wakeTime: String
    let onContinueToSystemPrompt: () -> Void
    let onNotNow: () -> Void

    var body: some View {
        OnboardingChapterScaffold(
            eyebrow: "OPTIONAL REMINDERS",
            title: "Get nudges at useful moments",
            subtitle: "Choose whether Koala may ask iOS for notification access."
        ) {
            VStack(spacing: 12) {
                OnboardingChapterFeatureCard(
                    symbol: "moon.fill",
                    title: "Wind-down reminder",
                    detail: "A quiet prompt before your \(bedtime) bedtime.",
                    tint: KoalaTheme.lavender
                )
                OnboardingChapterFeatureCard(
                    symbol: "sunrise.fill",
                    title: "Morning follow-through",
                    detail: "A reminder around your \(wakeTime) wake time when one is useful.",
                    tint: KoalaTheme.amber
                )
                OnboardingChapterFeatureCard(
                    symbol: "trophy.fill",
                    title: "League updates",
                    detail: "Optional progress updates without exposing private sleep data.",
                    tint: KoalaTheme.goodGreen
                )
            }

            OnboardingPrivacyBoundaryRow(
                title: "You can change this anytime",
                detail: "Notification access is controlled in iOS Settings. Choosing Not now does not block your plan.",
                symbol: "gearshape.fill",
                tint: KoalaTheme.teal
            )

            OnboardingPrototypeDisclosure(
                text: "The primary callback should present the real iOS permission prompt. This prototype does not request permission itself."
            )
        } actions: {
            OnboardingChapterPrimaryButton(
                title: "Continue to notification request",
                action: onContinueToSystemPrompt
            )
            OnboardingChapterSecondaryButton(title: "Not now", action: onNotNow)
        }
    }
}

struct OnboardingFirstHomeHandoffView: View {
    let mascotName: String
    let firstHabit: String
    let bedtime: String
    let wakeTime: String
    let restXP: Int
    let leagueName: String?
    let onOpenTonightPlan: () -> Void
    let onGoHome: () -> Void

    var body: some View {
        OnboardingChapterScaffold(
            eyebrow: "SETUP COMPLETE",
            title: "Tonight’s plan is ready",
            subtitle: "Start with one useful action. Everything else can wait until it is time."
        ) {
            OnboardingChapterMascot()

            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("YOUR FIRST HOME")
                        .font(KoalaTypography.style(.caption, weight: .black))
                        .tracking(1.0)
                        .foregroundStyle(KoalaTheme.iris)
                    Spacer()
                    Text("\(restXP) XP")
                        .font(KoalaTypography.style(.caption, weight: .black))
                        .foregroundStyle(KoalaTheme.goodGreen)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(KoalaTheme.goodGreen.opacity(0.11), in: Capsule())
                }

                handoffRow(
                    symbol: "sparkles",
                    title: "First habit",
                    value: firstHabit,
                    tint: KoalaTheme.goodGreen
                )
                handoffRow(
                    symbol: "moon.fill",
                    title: "Bedtime",
                    value: bedtime,
                    tint: KoalaTheme.lavender
                )
                handoffRow(
                    symbol: "sunrise.fill",
                    title: "Wake time",
                    value: wakeTime,
                    tint: KoalaTheme.amber
                )

                if let leagueName, !leagueName.isEmpty {
                    handoffRow(
                        symbol: "person.3.fill",
                        title: "League",
                        value: leagueName,
                        tint: KoalaTheme.iris
                    )
                }
            }
            .padding(20)
            .background(Color.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(Color.white, lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.07), radius: 18, y: 10)

            Text("\(cleanMascotName) will keep the next step visible without asking for a perfect night.")
                .font(KoalaTypography.style(.headline, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        } actions: {
            OnboardingChapterPrimaryButton(title: "Open tonight’s plan", action: onOpenTonightPlan)
            OnboardingChapterSecondaryButton(title: "Go to Home", action: onGoHome)
        }
    }

    private var cleanMascotName: String {
        let trimmed = mascotName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Your koala" : trimmed
    }

    private func handoffRow(
        symbol: String,
        title: String,
        value: String,
        tint: Color
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.subheadline, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)

            Text(title)
                .font(KoalaTypography.style(.subheadline, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)

            Spacer()

            Text(value)
                .font(KoalaTypography.style(.headline, weight: .bold))
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct OnboardingChapterScaffold<Content: View, Actions: View>: View {
    let eyebrow: String?
    let title: String
    let subtitle: String?
    let content: Content
    let actions: Actions

    init(
        eyebrow: String? = nil,
        title: String,
        subtitle: String? = nil,
        @ViewBuilder content: () -> Content,
        @ViewBuilder actions: () -> Actions
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.content = content()
        self.actions = actions()
    }

    var body: some View {
        OnboardingVerticalFit {
            VStack(spacing: 22) {
                VStack(spacing: 9) {
                    if let eyebrow, !eyebrow.isEmpty {
                        Text(eyebrow)
                            .font(KoalaTypography.style(.caption, weight: .black))
                            .tracking(1.3)
                            .foregroundStyle(KoalaTheme.iris)
                    }

                    Text(title)
                        .font(KoalaTypography.system(.largeTitle, design: .rounded, weight: .heavy))
                        .tracking(-0.5)
                        .foregroundStyle(KoalaTheme.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(KoalaTypography.style(.title3, weight: .medium))
                            .foregroundStyle(KoalaTheme.inkSub)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)

                content
            }
            .frame(maxWidth: 580)
            .padding(.horizontal, 22)
            .padding(.top, 24)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity)
        }
        .background(OnboardingChapterBackground())
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 5) {
                actions
            }
            .padding(.horizontal, 22)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(.ultraThinMaterial)
        }
    }
}

private struct OnboardingChapterBackground: View {
    var body: some View {
        LinearGradient(
            colors: [
                Color(hex: 0xF4F2FB),
                KoalaTheme.gamifiedCanvas,
                KoalaTheme.teal.opacity(0.13)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}

private struct OnboardingChapterMascot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title) private var size: CGFloat = 128
    @State private var isVisible = false

    var body: some View {
        ZStack {
            Circle()
                .fill(KoalaTheme.iris.opacity(0.10))
                .frame(width: size + 54, height: size + 54)
                .scaleEffect(isVisible ? 1 : 0.9)

            Image("KoalaCharacterSitting")
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .offset(y: isVisible || reduceMotion ? 0 : 7)
        }
        .frame(maxWidth: .infinity, minHeight: size + 62, alignment: .center)
        .accessibilityHidden(true)
        .onAppear {
            if reduceMotion {
                isVisible = true
            } else {
                withAnimation(.spring(response: 0.58, dampingFraction: 0.76)) {
                    isVisible = true
                }
            }
        }
    }
}

private struct OnboardingChapterFeatureCard: View {
    let symbol: String
    let title: String
    let detail: String
    let tint: Color

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.headline, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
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
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.88), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.96), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct OnboardingPrivacyBoundaryRow: View {
    let title: String
    let detail: String
    let symbol: String
    let tint: Color

    var body: some View {
        OnboardingChapterFeatureCard(
            symbol: symbol,
            title: title,
            detail: detail,
            tint: tint
        )
    }
}

private struct OnboardingPrototypeDisclosure: View {
    let text: String

    var body: some View {
        Label {
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "hammer.fill")
                .foregroundStyle(KoalaTheme.amber)
                .accessibilityHidden(true)
        }
        .font(KoalaTypography.style(.footnote, weight: .semibold))
        .foregroundStyle(KoalaTheme.inkSub)
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(KoalaTheme.amber.opacity(0.10), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

private struct OnboardingChapterProfilePreview: View {
    let displayName: String
    let avatar: OnboardingProfileAvatar
    let supportingText: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: avatar.symbol)
                .font(KoalaTypography.style(.title2, weight: .bold))
                .foregroundStyle(avatar.tint)
                .frame(width: 58, height: 58)
                .background(avatar.tint.opacity(0.13), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(displayName)
                    .font(KoalaTypography.style(.title3, weight: .black))
                    .foregroundStyle(KoalaTheme.ink)
                Text(supportingText)
                    .font(KoalaTypography.style(.subheadline, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
            }

            Spacer()

            Text("0 XP")
                .font(KoalaTypography.style(.subheadline, weight: .black))
                .foregroundStyle(KoalaTheme.goodGreen)
        }
        .padding(18)
        .background(Color.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

private struct OnboardingChapterPrimaryButton: View {
    let title: String
    var isDisabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(title)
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
        .buttonStyle(OnboardingChapterPressStyle())
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.48 : 1)
    }
}

private struct OnboardingChapterSecondaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .font(KoalaTypography.style(.subheadline, weight: .bold))
            .foregroundStyle(KoalaTheme.inkSub)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .buttonStyle(.plain)
    }
}

private struct OnboardingChapterPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.985 : 1))
            .brightness(configuration.isPressed ? -0.025 : 0)
            .animation(
                reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.8),
                value: configuration.isPressed
            )
    }
}

#if DEBUG
#Preview("Account sync") {
    OnboardingAccountSyncValueView(
        mascotName: "Kobi",
        onContinue: {},
        onNotNow: {}
    )
}

#Preview("First league") {
    OnboardingFirstLeaguePreviewView(
        leagueName: "Moonbeam League",
        members: OnboardingLeaguePreviewMember.deterministicPreview,
        promotionRank: 5,
        onContinue: {}
    )
}

#Preview("First Home handoff") {
    OnboardingFirstHomeHandoffView(
        mascotName: "Kobi",
        firstHabit: "Screen-free wind-down",
        bedtime: "11:30 PM",
        wakeTime: "7:30 AM",
        restXP: 10,
        leagueName: "Moonbeam League",
        onOpenTonightPlan: {},
        onGoHome: {}
    )
}
#endif
