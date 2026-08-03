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

    private var featuredPlan: KoalaPaywallPlan? {
        plans.first(where: \.isAnnual) ?? plans.first
    }

    private var secondaryPlans: [KoalaPaywallPlan] {
        guard let featuredPlan else { return plans }
        return plans.filter { $0.id != featuredPlan.id }
    }

    var body: some View {
        ZStack {
            KoalaPaywallPalette.canvas.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    heroArtwork

                    VStack(spacing: 20) {
                        valueProposition

                        if isPreparingPlans {
                            loadingPlans
                        } else {
                            if let featuredPlan {
                                featuredOffer(for: featuredPlan)
                                if !secondaryPlans.isEmpty {
                                    planDisclosure
                                }
                                if page == .plans {
                                    planPicker
                                        .transition(.opacity.combined(with: .move(edge: .top)))
                                }
                            } else {
                                unavailablePlans
                            }

                            benefitComparison
                            actions
                            legalLinks
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 2)
                    .padding(.bottom, 32)
                }
            }
            .accessibilityIdentifier("paywall.scroll")
        }
        .preferredColorScheme(.light)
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

    private var heroArtwork: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [
                    Color(hex: 0xD7C8FF),
                    Color(hex: 0xB9A4FA),
                    KoalaTheme.iris.opacity(0.86),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            paywallSparkles

            KoalaRiveTransientViewport(
                mood: .victory,
                contentScale: 2.18,
                verticalOffset: 0.04
            )
            .frame(width: 292, height: 252)
            .offset(y: 48)
            .shadow(color: Color(hex: 0x5143AE).opacity(0.24), radius: 24, y: 14)

            topBar
                .padding(.horizontal, 22)
                .padding(.top, 18)

            KoalaPaywallCloudEdge()
                .fill(KoalaPaywallPalette.canvas)
                .frame(height: 82)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(height: 322)
        .accessibilityElement(children: .contain)
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            if page == .plans && plans.contains(where: { $0.freeTrialDuration != nil }) {
                Button {
                    withAnimation(.snappy(duration: 0.34)) {
                        selectedPlanID = plans.first(where: { $0.freeTrialDuration != nil })?.id
                        page = .timeline
                    }
                    Haptics.impact(.light)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(KoalaTypography.symbol(size: 18, weight: .bold))
                        .foregroundStyle(KoalaPaywallPalette.ink)
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.58), in: Circle())
                        .overlay {
                            Circle().stroke(.white.opacity(0.72), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back to trial timeline")
            } else if context.source.requiresSubscription {
                Color.clear.frame(width: 44, height: 44)
            } else {
                Button {
                    paywalls.dismiss()
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(KoalaTypography.symbol(size: 18, weight: .bold))
                        .foregroundStyle(KoalaPaywallPalette.ink)
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.58), in: Circle())
                        .overlay {
                            Circle().stroke(.white.opacity(0.72), lineWidth: 1)
                        }
                    }
                .buttonStyle(.plain)
                .accessibilityLabel("Close paywall")
            }

            Spacer()
        }
    }

    private var paywallSparkles: some View {
        GeometryReader { proxy in
            ZStack {
                Image(systemName: "star.fill")
                    .font(KoalaTypography.symbol(size: 27, weight: .bold))
                    .foregroundStyle(KoalaTheme.gold)
                    .position(x: proxy.size.width * 0.14, y: 120)

                Image(systemName: "bolt.fill")
                    .font(KoalaTypography.symbol(size: 29, weight: .bold))
                    .foregroundStyle(Color(hex: 0xFFE382))
                    .rotationEffect(.degrees(-9))
                    .position(x: proxy.size.width * 0.86, y: 90)

                Image(systemName: "sparkles")
                    .font(KoalaTypography.symbol(size: 24, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .position(x: proxy.size.width * 0.83, y: 208)

                Circle()
                    .fill(.white.opacity(0.82))
                    .frame(width: 10, height: 10)
                    .position(x: proxy.size.width * 0.08, y: 218)
            }
        }
        .accessibilityHidden(true)
    }

    private var valueProposition: some View {
        VStack(spacing: 10) {
            HStack(spacing: 7) {
                Text("Koala Sleep")
                    .font(KoalaTypography.system(size: 20, weight: .heavy, role: .display))
                    .foregroundStyle(KoalaPaywallPalette.ink)

                Text("Plus")
                    .font(KoalaTypography.system(size: 16, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        LinearGradient(
                            colors: [KoalaTheme.iris, KoalaTheme.lavender],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
            }

            Text("Wake up \(Text("5x").foregroundColor(KoalaTheme.iris)) faster")
                .font(KoalaTypography.system(size: 40, weight: .black, role: .display))
                .foregroundStyle(KoalaPaywallPalette.ink)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.82)
                .lineLimit(1)

            if let personalization = context.personalization {
                Text("Your \(personalization.wakeTime) alarm and \(personalization.wakeQuest) Morning Quest, ready together.")
                    .font(KoalaTypography.system(size: 15, weight: .semibold))
                    .foregroundStyle(KoalaPaywallPalette.subtleInk)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            } else if context.feature != nil {
                Text(context.title)
                    .font(KoalaTypography.system(size: 15, weight: .semibold))
                    .foregroundStyle(KoalaPaywallPalette.subtleInk)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func featuredOffer(for plan: KoalaPaywallPlan) -> some View {
        Button {
            selectedPlanID = plan.id
            Haptics.impact(.light)
        } label: {
            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 10) {
                    Text("Most popular")
                        .font(KoalaTypography.system(size: 12, weight: .heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(KoalaTheme.iris, in: Capsule())

                    Spacer()

                    Text(plan.title)
                        .font(KoalaTypography.system(size: 12, weight: .semibold))
                        .foregroundStyle(KoalaPaywallPalette.subtleInk)
                }

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plan.offerTitle)
                            .font(KoalaTypography.system(size: 23, weight: .heavy))
                            .foregroundStyle(KoalaPaywallPalette.ink)
                            .minimumScaleFactor(0.78)
                            .lineLimit(1)

                        Text(plan.detail)
                            .font(KoalaTypography.system(size: 14, weight: .semibold))
                            .foregroundStyle(KoalaPaywallPalette.subtleInk)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 4)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(plan.monthlyEquivalent ?? plan.price)
                            .font(KoalaTypography.system(size: 24, weight: .heavy))
                            .foregroundStyle(KoalaPaywallPalette.ink)
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)

                        Text(plan.monthlyEquivalent == nil ? plan.title.lowercased() : "per month")
                            .font(KoalaTypography.system(size: 13, weight: .semibold))
                            .foregroundStyle(KoalaPaywallPalette.subtleInk)
                    }
                }
            }
            .padding(17)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(
                        selectedPlanID == plan.id ? KoalaTheme.iris : KoalaTheme.iris.opacity(0.44),
                        lineWidth: selectedPlanID == plan.id ? 2.5 : 1.5
                    )
            }
            .shadow(color: KoalaTheme.iris.opacity(0.10), radius: 18, y: 8)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("paywall.trial-timeline")
        .accessibilityElement(children: .combine)
    }

    private var planDisclosure: some View {
        Button {
            withAnimation(.snappy(duration: 0.34)) {
                page = page == .timeline ? .plans : .timeline
            }
            Haptics.impact(.light)
        } label: {
            HStack(spacing: 7) {
                Text(page == .timeline ? "Show more plans" : "Hide other plans")
                Image(systemName: page == .timeline ? "chevron.down" : "chevron.up")
                    .font(KoalaTypography.symbol(size: 13, weight: .bold))
            }
            .font(KoalaTypography.system(size: 15, weight: .semibold))
            .foregroundStyle(KoalaTheme.iris)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            page == .timeline
                ? (context.personalization == nil ? "See plans & pricing" : "Choose my plan")
                : "Hide other plans"
        )
        .accessibilityIdentifier("paywall.timeline.continue")
    }

    private var isPreparingPlans: Bool {
        plans.isEmpty && (!didRequestOfferingLoad || subscriptions.isLoadingPaywallPackages)
    }

    private var loadingPlans: some View {
        HStack(spacing: 14) {
            ProgressView()
                .tint(KoalaTheme.iris)
            Text("Checking your App Store offers…")
                .font(KoalaTypography.system(size: 16, weight: .semibold))
                .foregroundStyle(KoalaPaywallPalette.ink)
            Spacer(minLength: 0)
        }
        .padding(20)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityIdentifier("paywall.loading-plans")
    }

    private var unavailablePlans: some View {
        HStack(spacing: 13) {
            Image(systemName: "wifi.exclamationmark")
                .font(KoalaTypography.symbol(size: 20, weight: .semibold))
                .foregroundStyle(KoalaTheme.iris)
            Text("Koala couldn’t load App Store pricing yet. Please try again in a moment.")
                .font(KoalaTypography.system(size: 14, weight: .semibold))
                .foregroundStyle(KoalaPaywallPalette.subtleInk)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var planPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Other plans")
                .font(KoalaTypography.system(size: 16, weight: .heavy))
                .foregroundStyle(KoalaPaywallPalette.ink)

            ForEach(secondaryPlans) { plan in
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

    private var benefitComparison: some View {
        KoalaPaywallBenefitComparison()
    }

    private var actions: some View {
        VStack(spacing: 11) {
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
                .font(KoalaTypography.system(size: 18, weight: .heavy))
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

            if selectedPlan?.freeTrialDuration != nil {
                Label("No payment today. Easy to cancel.", systemImage: "checkmark.shield.fill")
                    .font(KoalaTypography.system(size: 13, weight: .semibold))
                    .foregroundStyle(KoalaPaywallPalette.subtleInk)
                    .accessibilityIdentifier("paywall.no-payment-today")
            }

            if !context.source.requiresSubscription {
                Button {
                    paywalls.dismiss()
                    dismiss()
                } label: {
                    Text("Continue free")
                        .font(KoalaTypography.system(size: 15, weight: .semibold))
                        .foregroundStyle(KoalaPaywallPalette.subtleInk)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }

            Button {
                Task { await subscriptions.restorePurchases(source: context.source) }
            } label: {
                HStack(spacing: 8) {
                    if subscriptions.isRestoring {
                        ProgressView().tint(KoalaPaywallPalette.subtleInk)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                    Text("Restore purchases")
                }
                .font(KoalaTypography.system(size: 14, weight: .semibold))
                .foregroundStyle(KoalaPaywallPalette.subtleInk)
            }
            .buttonStyle(.plain)
            .disabled(subscriptions.isRestoring)

            Text(subscriptionTermsText)
                .font(KoalaTypography.system(size: 12, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkMuted)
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
        .foregroundStyle(KoalaPaywallPalette.subtleInk)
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

private enum KoalaPaywallPalette {
    static let canvas = Color(hex: 0xFBFAFF)
    static let ink = Color(hex: 0x11131C)
    static let subtleInk = Color(hex: 0x697084)
}

private struct KoalaPaywallCloudEdge: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = rect.width
        let height = rect.height

        path.move(to: CGPoint(x: 0, y: height))
        path.addLine(to: CGPoint(x: 0, y: height * 0.48))
        path.addCurve(
            to: CGPoint(x: width * 0.21, y: height * 0.27),
            control1: CGPoint(x: width * 0.04, y: height * 0.08),
            control2: CGPoint(x: width * 0.15, y: height * 0.04)
        )
        path.addCurve(
            to: CGPoint(x: width * 0.42, y: height * 0.38),
            control1: CGPoint(x: width * 0.28, y: height * 0.20),
            control2: CGPoint(x: width * 0.34, y: height * 0.17)
        )
        path.addCurve(
            to: CGPoint(x: width * 0.60, y: height * 0.32),
            control1: CGPoint(x: width * 0.47, y: height * 0.06),
            control2: CGPoint(x: width * 0.56, y: height * 0.05)
        )
        path.addCurve(
            to: CGPoint(x: width * 0.79, y: height * 0.29),
            control1: CGPoint(x: width * 0.66, y: height * 0.13),
            control2: CGPoint(x: width * 0.74, y: height * 0.10)
        )
        path.addCurve(
            to: CGPoint(x: width, y: height * 0.48),
            control1: CGPoint(x: width * 0.86, y: height * 0.04),
            control2: CGPoint(x: width * 0.97, y: height * 0.12)
        )
        path.addLine(to: CGPoint(x: width, y: height))
        path.closeSubpath()
        return path
    }
}

private struct KoalaPaywallPlan: Identifiable {
    let id: String
    let title: String
    let detail: String
    let price: String
    let badge: String?
    let monthlyEquivalent: String?
    let package: Package?
    let renewalPrice: String
    let primaryButtonTitle: String
    let termsText: String
    let freeTrialDuration: KoalaOfferDuration?

    var isAnnual: Bool {
        title == "Annual"
    }

    var offerTitle: String {
        if let freeTrialDuration {
            return "\(freeTrialDuration.adjectiveText) free trial"
        }
        return price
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
        self.monthlyEquivalent = isAnnual ? package.storeProduct.localizedPricePerMonth : nil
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
        monthlyEquivalent: String?,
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
        self.monthlyEquivalent = monthlyEquivalent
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
                monthlyEquivalent: "$2.92",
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
                monthlyEquivalent: nil,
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

private struct KoalaPaywallBenefitComparison: View {
    private let benefits = [
        ("sunrise.fill", "Smart Wake & alarms"),
        ("checkmark.seal.fill", "Morning Quests & wake checks"),
        ("chart.xyaxis.line", "Full sleep history & insights"),
        ("moon.stars.fill", "All sleep sounds & challenges"),
    ]

    var body: some View {
        ZStack(alignment: .trailing) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(KoalaTheme.iris.opacity(0.075))
                .frame(width: 58)

            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Text("What you get")
                        .font(KoalaTypography.system(size: 21, weight: .heavy))
                        .foregroundStyle(KoalaPaywallPalette.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Text("Free")
                        .foregroundStyle(KoalaPaywallPalette.subtleInk)
                        .frame(width: 48)

                    Text("Plus")
                        .foregroundStyle(KoalaTheme.iris)
                        .frame(width: 58)
                }
                .font(KoalaTypography.system(size: 13, weight: .heavy))
                .padding(.bottom, 9)

                ForEach(Array(benefits.enumerated()), id: \.offset) { index, benefit in
                    if index > 0 {
                        Divider()
                            .overlay(KoalaTheme.cardTrack)
                            .padding(.leading, 42)
                    }

                    HStack(spacing: 6) {
                        HStack(spacing: 9) {
                            Image(systemName: benefit.0)
                                .font(KoalaTypography.symbol(size: 13, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(KoalaTheme.iris, in: Circle())

                            Text(benefit.1)
                                .font(KoalaTypography.system(size: 13, weight: .semibold))
                                .foregroundStyle(KoalaPaywallPalette.subtleInk)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Image(systemName: "minus.circle.fill")
                            .font(KoalaTypography.symbol(size: 19, weight: .semibold))
                            .foregroundStyle(Color(hex: 0xC3C6CE))
                            .frame(width: 48)
                            .accessibilityLabel("Not included with Free")

                        Image(systemName: "checkmark.circle.fill")
                            .font(KoalaTypography.symbol(size: 20, weight: .semibold))
                            .foregroundStyle(KoalaTheme.iris)
                            .frame(width: 58)
                            .accessibilityLabel("Included with Plus")
                    }
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(15)
        .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(KoalaTheme.cardTrack, lineWidth: 1)
        }
        .accessibilityIdentifier("paywall.benefits")
    }
}

private struct KoalaPaywallPlanRow: View {
    let plan: KoalaPaywallPlan
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(KoalaTypography.symbol(size: 24, weight: .heavy))
                .foregroundStyle(isSelected ? KoalaTheme.iris : KoalaTheme.inkMuted)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 5) {
                Text(plan.title)
                    .font(KoalaTypography.system(size: 19, weight: .heavy))
                    .foregroundStyle(KoalaPaywallPalette.ink)
                    .lineLimit(1)

                if let badge = plan.badge {
                    Text(badge)
                        .font(KoalaTypography.system(size: 11, weight: .heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(KoalaTheme.iris, in: Capsule())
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
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(isSelected ? KoalaTheme.iris : KoalaTheme.cardTrack, lineWidth: isSelected ? 2.5 : 1)
        }
        .shadow(color: KoalaTheme.iris.opacity(isSelected ? 0.10 : 0.04), radius: 14, y: 7)
        .accessibilityElement(children: .combine)
    }
}
