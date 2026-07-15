import SwiftUI
@preconcurrency import RevenueCat

struct KoalaPaywallView: View {
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @EnvironmentObject private var paywalls: PaywallCoordinator
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var selectedPlanID: String?
    @State private var purchaseUnavailableMessage: String?

    let context: KoalaPaywallContext

    private var plans: [KoalaPaywallPlan] {
        if subscriptions.paywallPackages.isEmpty {
            return KoalaPaywallPlan.fallbackPlans(showAnnualTrial: AppConfiguration.paywallSnapshot)
        }

        return subscriptions.paywallPackages.map { package in
            KoalaPaywallPlan(
                package: package,
                isTrialEligible: AppConfiguration.paywallSnapshot || subscriptions.isTrialEligible(for: package)
            )
        }
    }

    private var selectedPlan: KoalaPaywallPlan? {
        plans.first { $0.id == selectedPlanID }
    }

    private var selectedPackage: Package? {
        selectedPlan?.package
    }

    var body: some View {
        ZStack {
            KoalaTheme.nightSheetGradient.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    topBar
                    hero
                    planPicker
                    featureList
                    actions
                    legalLinks
                }
                .padding(.horizontal, 22)
                .padding(.top, 18)
                .padding(.bottom, 30)
            }
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(context.source == .onboarding)
        .task {
            await subscriptions.loadPaywallPackages()
            syncSelectedPlan()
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
    }

    private var topBar: some View {
        HStack {
            if context.source == .onboarding {
                Color.clear.frame(width: 38, height: 38)
            } else {
                Button {
                    paywalls.dismiss()
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .heavy))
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

            Text("Koala Plus")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(KoalaTheme.secondaryText)
                .lineLimit(1)
        }
    }

    private var hero: some View {
        VStack(spacing: 14) {
            Image("KoalaCharacter")
                .resizable()
                .scaledToFit()
                .frame(width: 126, height: 126)
                .shadow(color: KoalaTheme.lavender.opacity(0.34), radius: 26, y: 14)

            VStack(spacing: 8) {
                Text("Koala Plus")
                    .font(.system(size: 38, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.78)

                Text(heroSubtitle)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(KoalaTheme.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var heroSubtitle: String {
        if context.feature == nil {
            return "Premium features are being finalized."
        }

        return context.subtitle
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
            }
        }
    }

    private var featureList: some View {
        HomeCard(padding: 18) {
            VStack(spacing: 0) {
                KoalaPaywallFeatureRow(symbol: "sparkles", title: "Koala Plus", detail: "Premium features are being finalized.")
                paywallDivider
                KoalaPaywallFeatureRow(symbol: "heart.fill", title: "Keep supporting Koala", detail: "Help fund a calmer, privacy-focused sleep app.")
                paywallDivider
                KoalaPaywallFeatureRow(symbol: "lock.shield.fill", title: "Private by design", detail: "Koala keeps sleep notes and audio local.")
            }
        }
    }

    private var paywallDivider: some View {
        Divider()
            .overlay(KoalaTheme.cardTrack)
            .padding(.leading, 49)
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button {
                guard let selectedPackage else {
                    purchaseUnavailableMessage = subscriptions.errorMessage ?? "Koala Plus subscriptions are not available yet."
                    return
                }
                purchaseUnavailableMessage = nil
                Task { await subscriptions.purchase(selectedPackage) }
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
                .font(.system(size: 18, weight: .heavy, design: .rounded))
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

            if context.source != .onboarding {
                Button {
                    paywalls.dismiss()
                    dismiss()
                } label: {
                    Text("Continue free")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(.white.opacity(0.82))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                }
                .buttonStyle(.plain)
            }

            Button {
                Task { await subscriptions.restorePurchases() }
            } label: {
                HStack(spacing: 8) {
                    if subscriptions.isRestoring {
                        ProgressView().tint(KoalaTheme.secondaryText)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                    Text("Restore purchases")
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(KoalaTheme.secondaryText)
            }
            .buttonStyle(.plain)
            .disabled(subscriptions.isRestoring)

            Text(subscriptionTermsText)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(KoalaTheme.mutedText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if let message = paywallFeedbackMessage {
                Text(message)
                    .font(.footnote.weight(.semibold))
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
        if selectedPlan?.isTrialEligible == true {
            return "Start 7-day free trial"
        }
        return "Subscribe"
    }

    private var subscriptionTermsText: String {
        guard let selectedPlan, selectedPlan.isTrialEligible else {
            return "Auto-renews. Cancel anytime in App Store settings."
        }

        return "Free for 7 days, then \(selectedPlan.renewalPrice). Auto-renews unless canceled in App Store settings."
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
        .font(.footnote.weight(.semibold))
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
}

private struct KoalaPaywallPlan: Identifiable {
    let id: String
    let title: String
    let detail: String
    let price: String
    let badge: String?
    let package: Package?
    let isTrialEligible: Bool
    let renewalPrice: String

    var isAnnual: Bool {
        title == "Annual"
    }

    init(package: Package, isTrialEligible: Bool) {
        let productID = package.storeProduct.productIdentifier.lowercased()
        let isAnnual = package.packageType == .annual || productID.contains("annual") || productID.contains("year")
        let isMonthly = package.packageType == .monthly || productID.contains("month")
        let renewalPrice = "\(package.localizedPriceString) / \(isAnnual ? "year" : "month")"

        self.id = package.identifier
        self.title = isAnnual ? "Annual" : (isMonthly ? "Monthly" : package.storeProduct.localizedTitle)
        self.detail = isAnnual && isTrialEligible
            ? "Then \(renewalPrice)"
            : (isAnnual ? "Koala Plus for a year" : (isMonthly ? "Flexible monthly access" : "Koala Plus access"))
        self.price = isAnnual && isTrialEligible ? "7 days free" : renewalPrice
        self.badge = isAnnual ? "Best value" : nil
        self.package = package
        self.isTrialEligible = isAnnual && isTrialEligible
        self.renewalPrice = renewalPrice
    }

    private init(
        id: String,
        title: String,
        detail: String,
        price: String,
        badge: String?,
        isTrialEligible: Bool,
        renewalPrice: String
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.price = price
        self.badge = badge
        self.package = nil
        self.isTrialEligible = isTrialEligible
        self.renewalPrice = renewalPrice
    }

    static func fallbackPlans(showAnnualTrial: Bool) -> [KoalaPaywallPlan] {
        [
            KoalaPaywallPlan(
                id: "fallback_annual",
                title: "Annual",
                detail: showAnnualTrial ? "Then $29.99 / year" : "Koala Plus for a year",
                price: showAnnualTrial ? "7 days free" : "$29.99 / year",
                badge: "Best value",
                isTrialEligible: showAnnualTrial,
                renewalPrice: "$29.99 / year"
            ),
            KoalaPaywallPlan(
                id: "fallback_monthly",
                title: "Monthly",
                detail: "Flexible monthly access",
                price: "$4.99 / month",
                badge: nil,
                isTrialEligible: false,
                renewalPrice: "$4.99 / month"
            )
        ]
    }
}

private struct KoalaPaywallPlanRow: View {
    let plan: KoalaPaywallPlan
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 24, weight: .heavy))
                .foregroundStyle(isSelected ? KoalaTheme.iris : KoalaTheme.inkMuted)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 5) {
                Text(plan.title)
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                    .lineLimit(1)

                if let badge = plan.badge {
                    Text(badge)
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(KoalaTheme.goodGreen, in: Capsule())
                        .lineLimit(1)
                }

                Text(plan.detail)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Text(plan.price)
                .font(.system(size: 16, weight: .heavy, design: .rounded))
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
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(KoalaTheme.iris)
                .frame(width: 36, height: 36)
                .background(KoalaTheme.iris.opacity(0.16), in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
    }
}
