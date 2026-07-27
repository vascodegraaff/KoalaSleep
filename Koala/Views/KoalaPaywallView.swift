import SwiftUI
@preconcurrency import RevenueCat

struct KoalaPaywallView: View {
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @EnvironmentObject private var paywalls: PaywallCoordinator
    @EnvironmentObject private var analyticsConsent: AnalyticsConsentController
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var selectedPlanID: String?
    @State private var purchaseUnavailableMessage: String?
    @State private var didTrackMixpanelPresentation = false
    @State private var didTrackRevenueCatPresentation = false
    @State private var didRequestOfferingLoad = false
    @State private var page: KoalaPaywallPage = .timeline

    let context: KoalaPaywallContext

    private var plans: [KoalaPaywallPlan] {
        if AppConfiguration.paywallSnapshot {
            return KoalaPaywallPlan.fallbackPlans
        }

        return subscriptions.paywallPackages.map { package in
            KoalaPaywallPlan(
                package: package,
                isIntroductoryOfferEligible: subscriptions.isIntroductoryOfferEligible(for: package)
            )
        }
    }

    private var selectedPlan: KoalaPaywallPlan? {
        plans.first { $0.id == selectedPlanID }
            ?? plans.first(where: \.isAnnual)
            ?? plans.first
    }

    private var selectedPackage: Package? {
        selectedPlan?.package
    }

    var body: some View {
        ZStack {
            KoalaTheme.nightSheetGradient.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    topBar
                    hero
                    if isPreparingPlans {
                        loadingPlans
                    } else if isShowingTrialTimeline {
                        if context.personalization != nil {
                            outcomeList
                        }
                        trialTimeline
                        timelineContinueButton
                    } else {
                        planPicker
                        noPaymentDueNotice
                        actions
                        if context.personalization == nil {
                            featureList
                        }
                        legalLinks
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 18)
                .padding(.bottom, 30)
            }
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(context.source.requiresSubscription)
        .onAppear(perform: trackMixpanelPresentationIfNeeded)
        .task {
            didRequestOfferingLoad = true
            await subscriptions.loadPaywallPackages()
            syncSelectedPlan()
            trackRevenueCatPresentationIfNeeded()
        }
        .onChange(of: plans.map(\.id)) { _, _ in
            syncSelectedPlan()
        }
        .onChange(of: subscriptions.hasKoalaPlus) { _, hasKoalaPlus in
            if hasKoalaPlus {
                paywalls.dismiss()
                dismiss()
            }
        }
        .onChange(of: subscriptions.isLoadingPaywallPackages) { _, isLoading in
            guard !isLoading else { return }
            syncSelectedPlan()
            trackRevenueCatPresentationIfNeeded()
        }
        .onChange(of: analyticsConsent.hasGrantedConsent) { _, hasGrantedConsent in
            guard hasGrantedConsent else { return }
            trackRevenueCatPresentationIfNeeded()
        }
    }

    private var topBar: some View {
        HStack {
            if page == .plans && plans.contains(where: { $0.freeTrialDuration != nil }) {
                Button {
                    withAnimation(.snappy(duration: 0.34)) {
                        selectedPlanID = plans.first(where: { $0.freeTrialDuration != nil })?.id
                        page = .timeline
                    }
                    Haptics.impact(.light)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(KoalaTypography.system(size: 16, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(.white.opacity(0.10), in: Circle())
                        .overlay {
                            Circle().stroke(.white.opacity(0.12), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back to trial timeline")
            } else if context.source.requiresSubscription {
                Color.clear.frame(width: 38, height: 38)
            } else {
                Button {
                    paywalls.dismiss()
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(KoalaTypography.system(size: 15, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(.white.opacity(0.10), in: Circle())
                        .overlay {
                            Circle().stroke(.white.opacity(0.12), lineWidth: 1)
                        }
                    }
                .buttonStyle(.plain)
                .accessibilityLabel("Close paywall")
            }

            Spacer()

            Text(
                isShowingTrialTimeline
                    ? (context.personalization == nil ? "How your trial works" : "Your personalized plan")
                    : "Koala Plus"
            )
                .font(KoalaTypography.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(KoalaTheme.secondaryText)
                .lineLimit(1)
        }
    }

    private var hero: some View {
        VStack(spacing: 12) {
            ZStack {
                KoalaRiveCharacter(mood: .victory)
                    .frame(width: 228, height: 164)
                    .scaleEffect(1.72)
            }
            .frame(width: 228, height: 164)
            .clipped()
            .shadow(color: KoalaTheme.lavender.opacity(0.34), radius: 26, y: 14)

            VStack(spacing: 8) {
                Text(heroTitle)
                    .font(KoalaTypography.system(size: 36, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.78)

                if let heroSubtitle {
                    Text(heroSubtitle)
                        .font(KoalaTypography.system(size: 17, weight: .semibold))
                        .foregroundStyle(KoalaTheme.secondaryText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityElement(children: .combine)
    }

    private var heroTitle: String {
        if context.personalization != nil {
            return isShowingTrialTimeline
                ? "Keep your 21-day sleep reset"
                : "Choose how to keep your plan"
        }
        if isShowingTrialTimeline, let duration = selectedPlan?.freeTrialDuration {
            return "Start your \(duration.adjectiveText) free trial"
        }
        return context.title
    }

    private var heroSubtitle: String? {
        if let personalization = context.personalization {
            if isShowingTrialTimeline {
                return "Built for your goal to \(personalization.goal.lowercased()), from \(personalization.bedtime) tonight to \(personalization.wakeTime) tomorrow."
            }
            return "Keep your routine, wake-up quest, and next step ready every night."
        }
        if isShowingTrialTimeline {
            return nil
        }
        if selectedPlan?.freeTrialDuration == nil {
            return "Get every Koala sleep tool with flexible premium access."
        }
        return context.subtitle
    }

    private var isShowingTrialTimeline: Bool {
        page == .timeline && selectedPlan?.freeTrialDuration != nil
    }

    private var isPreparingPlans: Bool {
        plans.isEmpty && (!didRequestOfferingLoad || subscriptions.isLoadingPaywallPackages)
    }

    private var loadingPlans: some View {
        HomeCard(padding: 22) {
            HStack(spacing: 14) {
                ProgressView()
                    .tint(KoalaTheme.iris)
                Text("Checking your App Store offers…")
                    .font(KoalaTypography.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                Spacer(minLength: 0)
            }
        }
        .accessibilityIdentifier("paywall.loading-plans")
    }

    @ViewBuilder
    private var trialTimeline: some View {
        if let selectedPlan, let duration = selectedPlan.freeTrialDuration {
            KoalaTrialTimelineCard(
                duration: duration,
                renewalPrice: selectedPlan.renewalPrice
            )
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private var planPicker: some View {
        VStack(spacing: 12) {
            ForEach(plans) { plan in
                Button {
                    selectedPlanID = plan.id
                    Haptics.impact(.light)
                } label: {
                    KoalaPaywallPlanRow(plan: plan, isSelected: selectedPlanID == plan.id)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("paywall.plan.\(plan.id)")
            }
        }
    }

    private var timelineContinueButton: some View {
        Button {
            withAnimation(.snappy(duration: 0.34)) {
                page = .plans
            }
            Haptics.impact(.medium)
        } label: {
            Text(context.personalization == nil ? "See plans & pricing" : "Choose my plan")
                .font(KoalaTypography.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 17)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(KoalaTheme.iris)
                )
                .shadow(color: KoalaTheme.iris.opacity(0.34), radius: 18, y: 10)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("paywall.timeline.continue")
    }

    private var outcomeList: some View {
        HomeCard(padding: 18) {
            VStack(spacing: 0) {
                KoalaPaywallFeatureRow(
                    symbol: "sunrise.fill",
                    title: wakeOutcomeTitle,
                    detail: wakeOutcomeDetail
                )
                paywallDivider
                KoalaPaywallFeatureRow(
                    symbol: "chart.xyaxis.line",
                    title: "See which nights make mornings easier",
                    detail: patternOutcomeDetail
                )
                paywallDivider
                KoalaPaywallFeatureRow(
                    symbol: "checkmark.seal.fill",
                    title: "Know exactly what to do next",
                    detail: nextStepOutcomeDetail
                )
            }
        }
        .accessibilityIdentifier("paywall.personalized-outcomes")
    }

    private var featureList: some View {
        HomeCard(padding: 18) {
            VStack(spacing: 0) {
                KoalaPaywallFeatureRow(
                    symbol: "chart.xyaxis.line",
                    title: "Complete sleep insights",
                    detail: "Track your nights, sleep phases, patterns, and progress over time."
                )
                paywallDivider
                KoalaPaywallFeatureRow(
                    symbol: "moon.stars.fill",
                    title: "Every sleep tool",
                    detail: "Use all calming sounds, Smart Wake controls, and guided challenges."
                )
                paywallDivider
                KoalaPaywallFeatureRow(
                    symbol: "lock.shield.fill",
                    title: "Private by design",
                    detail: "Your sleep notes and recordings stay on this device."
                )
            }
        }
    }

    private var wakeOutcomeTitle: String {
        guard let personalization = context.personalization else {
            return "Get out of bed without another snooze"
        }
        return "Get out of bed with \(personalization.wakeQuest)"
    }

    private var wakeOutcomeDetail: String {
        guard let personalization = context.personalization else {
            return "Finish a real-world wake-up quest so your alarm ends with you on your feet."
        }
        return "Your \(personalization.wakeTime) alarm ends with a real-world quest—not another snooze."
    }

    private var patternOutcomeDetail: String {
        guard let personalization = context.personalization else {
            return "Connect your tracked nights to the mornings that actually felt better."
        }
        return "Compare tracked nights against your \(personalization.bedtime)–\(personalization.wakeTime) routine."
    }

    private var nextStepOutcomeDetail: String {
        guard let personalization = context.personalization else {
            return "Turn your sleep patterns into one practical adjustment for the next night."
        }
        return "Start with “\(personalization.firstHabit),” then adjust as your sleep patterns become clear."
    }

    private var paywallDivider: some View {
        Divider()
            .overlay(KoalaTheme.cardTrack)
            .padding(.leading, 49)
    }

    @ViewBuilder
    private var noPaymentDueNotice: some View {
        if selectedPlan?.freeTrialDuration != nil {
            Label("No payment due today", systemImage: "checkmark.circle.fill")
                .font(KoalaTypography.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .accessibilityIdentifier("paywall.no-payment-today")
        }
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button {
                guard let selectedPackage else {
                    purchaseUnavailableMessage = subscriptions.errorMessage ?? "Koala Plus subscriptions are not available yet."
                    return
                }
                purchaseUnavailableMessage = nil
                Task { await subscriptions.purchase(selectedPackage, source: context.source) }
            } label: {
                HStack(spacing: 9) {
                    if subscriptions.isPurchasing {
                        ProgressView()
                            .tint(.white)
                    }
                    Text(primaryButtonTitle)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }
                .font(KoalaTypography.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 17)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(KoalaTheme.iris)
                )
                .shadow(color: KoalaTheme.iris.opacity(0.34), radius: 18, y: 10)
            }
            .buttonStyle(.plain)
            .disabled(isPrimaryButtonDisabled)
            .opacity(isPrimaryButtonDisabled ? 0.68 : 1)

            if !context.source.requiresSubscription {
                Button {
                    paywalls.dismiss()
                    dismiss()
                } label: {
                    Text("Continue free")
                        .font(KoalaTypography.system(size: 16, weight: .heavy))
                        .foregroundStyle(.white.opacity(0.82))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                }
                .buttonStyle(.plain)
            }

            Button {
                Task { await subscriptions.restorePurchases(source: context.source) }
            } label: {
                HStack(spacing: 8) {
                    if subscriptions.isRestoring {
                        ProgressView().tint(KoalaTheme.secondaryText)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                    Text("Restore purchases")
                }
                .font(KoalaTypography.system(size: 14, weight: .semibold))
                .foregroundStyle(KoalaTheme.secondaryText)
            }
            .buttonStyle(.plain)
            .disabled(subscriptions.isRestoring)

            Text(subscriptionTermsText)
                .font(KoalaTypography.system(size: 12, weight: .semibold))
                .foregroundStyle(KoalaTheme.mutedText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if let message = paywallFeedbackMessage {
                Text(message)
                    .font(KoalaTypography.style(.footnote, weight: .semibold))
                    .foregroundStyle(KoalaTheme.amber)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var primaryButtonTitle: String {
        if subscriptions.isPurchasing {
            return "Starting purchase"
        }
        if subscriptions.isLoadingPaywallPackages {
            return "Loading prices"
        }
        if selectedPackage == nil && !AppConfiguration.paywallSnapshot {
            return "Subscriptions unavailable"
        }
        return selectedPlan?.primaryButtonTitle ?? "Subscribe"
    }

    private var subscriptionTermsText: String {
        guard let selectedPlan else {
            return "Auto-renews. Cancel anytime in App Store settings."
        }
        return selectedPlan.termsText
    }

    private var paywallFeedbackMessage: String? {
        if let purchaseUnavailableMessage {
            return purchaseUnavailableMessage
        }
        if let message = subscriptions.errorMessage, !AppConfiguration.paywallSnapshot {
            return message
        }
        return nil
    }

    private var isPrimaryButtonDisabled: Bool {
        if AppConfiguration.paywallSnapshot {
            return false
        }
        return selectedPackage == nil || subscriptions.isPurchasing || subscriptions.isLoadingPaywallPackages
    }

    private var legalLinks: some View {
        HStack(spacing: 18) {
            Button("Terms") {
                openURL(URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
            }
            Button("Privacy") {
                openURL(URL(string: "https://vascodegraaff.github.io/KoalaSleep/privacy-policy.html")!)
            }
        }
        .font(KoalaTypography.style(.footnote, weight: .semibold))
        .foregroundStyle(KoalaTheme.secondaryText)
    }

    private func syncSelectedPlan() {
        guard !plans.isEmpty else {
            selectedPlanID = nil
            return
        }

        if let selectedPlanID, plans.contains(where: { $0.id == selectedPlanID }) {
            return
        }

        selectedPlanID = plans.first(where: \.isAnnual)?.id ?? plans.first?.id
    }

    private func trackMixpanelPresentationIfNeeded() {
        guard !didTrackMixpanelPresentation else { return }
        didTrackMixpanelPresentation = true
        AnalyticsService.shared.trackPaywallViewed(source: context.source, feature: context.feature)
    }

    private func trackRevenueCatPresentationIfNeeded() {
        guard
            !didTrackRevenueCatPresentation,
            didRequestOfferingLoad,
            !subscriptions.isLoadingPaywallPackages,
            analyticsConsent.hasGrantedConsent
        else { return }

        didTrackRevenueCatPresentation = true
        subscriptions.trackCustomPaywallImpression(paywallID: revenueCatPaywallID)
    }

    private var revenueCatPaywallID: String {
        let feature = context.feature?.rawValue ?? "general"
        return "koala_plus_\(context.source.rawValue)_\(feature)"
    }
}

private enum KoalaPaywallPage {
    case timeline
    case plans
}

private struct KoalaPaywallPlan: Identifiable {
    let id: String
    let title: String
    let detail: String
    let price: String
    let badge: String?
    let package: Package?
    let renewalPrice: String
    let primaryButtonTitle: String
    let termsText: String
    let freeTrialDuration: KoalaOfferDuration?

    var isAnnual: Bool {
        title == "Annual"
    }

    init(
        package: Package,
        isIntroductoryOfferEligible: Bool
    ) {
        let productID = package.storeProduct.productIdentifier.lowercased()
        let isAnnual = package.packageType == .annual || productID.contains("annual") || productID.contains("year")
        let isWeekly = package.packageType == .weekly || productID.contains("week")
        let isMonthly = package.packageType == .monthly || productID.contains("month")
        let renewalPeriod = KoalaOfferDuration(
            period: package.storeProduct.subscriptionPeriod,
            numberOfPeriods: 1
        )
        let renewalUnit = renewalPeriod?.unitName(plural: false) ?? (isAnnual ? "year" : (isWeekly ? "week" : "month"))
        let renewalPrice = "\(package.localizedPriceString) / \(renewalUnit)"
        let introductoryDiscount = isIntroductoryOfferEligible
            ? package.storeProduct.introductoryDiscount
            : nil
        let introductoryDuration = introductoryDiscount.flatMap {
            KoalaOfferDuration(period: $0.subscriptionPeriod, numberOfPeriods: $0.numberOfPeriods)
        }

        self.id = package.identifier
        self.title = isAnnual ? "Annual" : (isWeekly ? "Weekly" : (isMonthly ? "Monthly" : package.storeProduct.localizedTitle))
        self.badge = isAnnual ? "Best value" : nil
        self.package = package
        self.renewalPrice = renewalPrice

        switch introductoryDiscount?.paymentMode {
        case .freeTrial:
            let duration = introductoryDuration?.displayText ?? "the trial period"
            self.price = "\(duration) free"
            self.detail = "Then \(renewalPrice)"
            self.primaryButtonTitle = "Start \(introductoryDuration?.adjectiveText ?? "") free trial"
            self.termsText = "Free for \(duration), then \(renewalPrice). Auto-renews unless canceled in App Store settings."
            self.freeTrialDuration = introductoryDuration
        case .payAsYouGo, .payUpFront:
            let introductoryPrice = introductoryDiscount?.localizedPriceString ?? package.localizedPriceString
            let duration = introductoryDuration?.displayText ?? "the introductory period"
            self.price = "\(introductoryPrice) for \(duration)"
            self.detail = "Then \(renewalPrice)"
            self.primaryButtonTitle = "Subscribe for \(introductoryPrice)"
            self.termsText = "\(introductoryPrice) for \(duration), then \(renewalPrice). Auto-renews unless canceled in App Store settings."
            self.freeTrialDuration = nil
        case nil:
            self.price = renewalPrice
            self.detail = isAnnual ? "Koala Plus for a year" : (isWeekly ? "Flexible weekly access" : "Koala Plus access")
            self.primaryButtonTitle = "Subscribe"
            self.termsText = "\(renewalPrice). Auto-renews unless canceled in App Store settings."
            self.freeTrialDuration = nil
        @unknown default:
            self.price = renewalPrice
            self.detail = "Koala Plus access"
            self.primaryButtonTitle = "Subscribe"
            self.termsText = "\(renewalPrice). Auto-renews unless canceled in App Store settings."
            self.freeTrialDuration = nil
        }
    }

    private init(
        id: String,
        title: String,
        detail: String,
        price: String,
        badge: String?,
        renewalPrice: String,
        primaryButtonTitle: String,
        termsText: String,
        freeTrialDuration: KoalaOfferDuration?
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.price = price
        self.badge = badge
        self.package = nil
        self.renewalPrice = renewalPrice
        self.primaryButtonTitle = primaryButtonTitle
        self.termsText = termsText
        self.freeTrialDuration = freeTrialDuration
    }

    static let fallbackPlans: [KoalaPaywallPlan] = {
        [
            KoalaPaywallPlan(
                id: "fallback_annual",
                title: "Annual",
                detail: "Then $34.99 / year",
                price: "1 week free",
                badge: "Best value",
                renewalPrice: "$34.99 / year",
                primaryButtonTitle: "Start 1-week free trial",
                termsText: "Free for 1 week, then $34.99 / year. Auto-renews unless canceled in App Store settings.",
                freeTrialDuration: KoalaOfferDuration(value: 1, unit: .week)
            ),
            KoalaPaywallPlan(
                id: "fallback_weekly",
                title: "Weekly",
                detail: "Flexible weekly access",
                price: "$6.99 / week",
                badge: nil,
                renewalPrice: "$6.99 / week",
                primaryButtonTitle: "Subscribe",
                termsText: "$6.99 / week. Auto-renews unless canceled in App Store settings.",
                freeTrialDuration: nil
            )
        ]
    }()
}

private struct KoalaOfferDuration {
    let value: Int
    let unit: SubscriptionPeriod.Unit

    init(value: Int, unit: SubscriptionPeriod.Unit) {
        self.value = value
        self.unit = unit
    }

    init?(period: SubscriptionPeriod?, numberOfPeriods: Int) {
        guard let period else { return nil }
        self.value = period.value * numberOfPeriods
        self.unit = period.unit
    }

    var displayText: String {
        "\(value) \(unitName(plural: value != 1))"
    }

    var adjectiveText: String {
        "\(value)-\(unitName(plural: false))"
    }

    func unitName(plural: Bool) -> String {
        let singular: String
        switch unit {
        case .day: singular = "day"
        case .week: singular = "week"
        case .month: singular = "month"
        case .year: singular = "year"
        @unknown default: singular = "day"
        }
        return plural ? singular + "s" : singular
    }
}

private struct KoalaTrialTimelineCard: View {
    let duration: KoalaOfferDuration
    let renewalPrice: String

    var body: some View {
        VStack(spacing: 0) {
            KoalaTrialTimelineStep(
                symbol: "lock.open.fill",
                title: "Today",
                detail: "Your complete Koala Plus plan unlocks.",
                tint: KoalaTheme.goodGreen,
                connectsToNext: true
            )
            KoalaTrialTimelineStep(
                symbol: "bell.badge.fill",
                title: reminderTitle,
                detail: "We’ll remind you before your trial ends if notifications are allowed.",
                tint: KoalaTheme.amber,
                connectsToNext: true
            )
            KoalaTrialTimelineStep(
                symbol: "crown.fill",
                title: "In \(duration.displayText) – Billing Starts",
                detail: "\(renewalPrice) unless canceled before the trial ends.",
                tint: KoalaTheme.iris,
                connectsToNext: false
            )
        }
        .padding(.horizontal, 17)
        .padding(.vertical, 8)
        .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.18), radius: 18, y: 10)
        .accessibilityIdentifier("paywall.trial-timeline")
    }

    private var reminderTitle: String {
        switch duration.unit {
        case .day where duration.value > 1:
            "In \(duration.value - 1) Days – Reminder"
        case .week where duration.value == 1:
            "In 6 Days – Reminder"
        default:
            "Before Renewal – Reminder"
        }
    }
}

private struct KoalaTrialTimelineStep: View {
    let symbol: String
    let title: String
    let detail: String
    let tint: Color
    let connectsToNext: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            VStack(spacing: 0) {
                Image(systemName: symbol)
                    .font(KoalaTypography.system(size: 15, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(tint, in: Circle())

                if connectsToNext {
                    Rectangle()
                        .fill(tint.opacity(0.46))
                        .frame(width: 3, height: 42)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(KoalaTypography.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text(detail)
                    .font(KoalaTypography.system(size: 13, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 4)
            .padding(.bottom, connectsToNext ? 10 : 12)

            Spacer(minLength: 0)
        }
    }
}

private struct KoalaPaywallPlanRow: View {
    let plan: KoalaPaywallPlan
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(KoalaTypography.system(size: 24, weight: .heavy))
                .foregroundStyle(isSelected ? KoalaTheme.iris : KoalaTheme.inkMuted)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 5) {
                Text(plan.title)
                    .font(KoalaTypography.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                    .lineLimit(1)

                if let badge = plan.badge {
                    Text(badge)
                        .font(KoalaTypography.system(size: 11, weight: .heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(KoalaTheme.goodGreen, in: Capsule())
                        .lineLimit(1)
                }

                Text(plan.detail)
                    .font(KoalaTypography.system(size: 13, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Text(plan.price)
                .font(KoalaTypography.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
                .minimumScaleFactor(0.78)
                .frame(minWidth: 94, alignment: .trailing)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 92)
        .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(isSelected ? KoalaTheme.iris : Color.white.opacity(0.16), lineWidth: isSelected ? 3 : 1)
        }
        .shadow(color: Color.black.opacity(isSelected ? 0.22 : 0.14), radius: isSelected ? 18 : 12, y: 8)
        .accessibilityElement(children: .combine)
    }
}

private struct KoalaPaywallFeatureRow: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: symbol)
                .font(KoalaTypography.system(size: 16, weight: .heavy))
                .foregroundStyle(KoalaTheme.iris)
                .frame(width: 36, height: 36)
                .background(KoalaTheme.iris.opacity(0.16), in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(KoalaTypography.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail)
                    .font(KoalaTypography.system(size: 14, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
    }
}
