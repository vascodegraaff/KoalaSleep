import Foundation
@preconcurrency import RevenueCat

enum KoalaPlusFeature: String, Identifiable {
    case onboarding
    case advancedStats
    case sleepHistory
    case sleepSounds
    case smartWake
    case challenges

    var id: String { rawValue }

    var title: String {
        switch self {
        case .onboarding:
            return "Unlock Koala Sleep"
        case .advancedStats:
            return "Unlock advanced sleep stats"
        case .sleepHistory:
            return "Unlock your full sleep history"
        case .sleepSounds:
            return "Unlock every sleep sound"
        case .smartWake:
            return "Unlock Smart Wake"
        case .challenges:
            return "Unlock sleep challenges"
        }
    }

    var subtitle: String {
        switch self {
        case .onboarding:
            return "Start your free trial to access every Koala sleep tool."
        case .advancedStats:
            return "See deeper trends, sleep phases, and progress over time."
        case .sleepHistory:
            return "Explore every recorded night and spot long-term patterns."
        case .sleepSounds:
            return "Settle in with Koala's complete library of calming sounds."
        case .smartWake:
            return "Wake more gently inside your personalized alarm window."
        case .challenges:
            return "Build lasting sleep habits with guided challenges."
        }
    }

    var symbol: String {
        switch self {
        case .onboarding: "moon.stars.fill"
        case .advancedStats: "chart.xyaxis.line"
        case .sleepHistory: "calendar"
        case .sleepSounds: "speaker.wave.2.fill"
        case .smartWake: "sparkles"
        case .challenges: "rosette"
        }
    }
}

struct KoalaPaywallContext: Identifiable, Equatable {
    enum Source: String {
        case onboarding
        case subscriptionAccess
        case profile
        case feature

        var requiresSubscription: Bool {
            self == .onboarding || self == .subscriptionAccess
        }
    }

    let id = UUID()
    var source: Source
    var feature: KoalaPlusFeature?
    var personalization: KoalaPaywallPersonalization? = nil

    var title: String {
        feature?.title ?? "Koala Plus"
    }

    var subtitle: String {
        feature?.subtitle ?? "Unlock sleep tracking, complete insights, calming sounds, Smart Wake, and guided challenges."
    }
}

struct KoalaPaywallPersonalization: Equatable {
    let goal: String
    let bedtime: String
    let wakeTime: String
    let firstHabit: String
    let wakeQuest: String
}

@MainActor
final class PaywallCoordinator: ObservableObject {
    @Published var activePaywall: KoalaPaywallContext?

    func present(
        _ feature: KoalaPlusFeature? = nil,
        source: KoalaPaywallContext.Source = .feature,
        personalization: KoalaPaywallPersonalization? = nil
    ) {
        activePaywall = KoalaPaywallContext(
            source: source,
            feature: feature,
            personalization: personalization
        )
    }

    func dismiss() {
        activePaywall = nil
    }
}

@MainActor
final class SubscriptionStore: NSObject, ObservableObject {
    static let entitlementID = "koala_plus"
    static let offeringID = "default"
    static let weeklyProductID = "koala_plus_weekly"
    static let yearlyProductID = "koala_plus_yearly"

    @Published private(set) var customerInfo: CustomerInfo?
    @Published private(set) var paywallPackages: [Package] = []
    @Published private(set) var currentOffering: Offering?
    @Published private(set) var introductoryOfferEligibleProductIDs: Set<String> = []
    @Published private(set) var isConfigured = false
    @Published private(set) var hasCompletedAccessCheck = false
    @Published private(set) var isRefreshing = false
    @Published private(set) var isLoadingPaywallPackages = false
    @Published private(set) var isPurchasing = false
    @Published private(set) var isRestoring = false
    @Published private var didUnlockForcedFreeReplay = false
    @Published var errorMessage: String?
    private var identifiedAccountUserID: UUID?

    var hasKoalaPlus: Bool {
        if Self.forcePremiumForUITest { return true }
        if Self.forceFreeForUITest && !didUnlockForcedFreeReplay { return false }
        return customerInfo?.entitlements[Self.entitlementID]?.isActive == true
    }

    var statusLabel: String {
        if hasKoalaPlus { return "Active" }
        if isConfigured { return "Free" }
        return "Setup needed"
    }

    var isAccessStatusReady: Bool {
        Self.forcePremiumForUITest || Self.forceFreeForUITest || hasCompletedAccessCheck
    }

    /// Alarm shutdown must only run when RevenueCat has a real entitlement record
    /// that is now inactive. A missing customer response, SDK configuration failure,
    /// or a user who has never subscribed is not evidence that a paid plan expired.
    var shouldDisableAlarmsForExpiredSubscription: Bool {
        let entitlement = customerInfo?.entitlements[Self.entitlementID]
        return Self.shouldDisableAlarmsForExpiredSubscription(
            hasEntitlementRecord: entitlement != nil,
            entitlementIsActive: entitlement?.isActive == true
        )
    }

    static func shouldDisableAlarmsForExpiredSubscription(
        hasEntitlementRecord: Bool,
        entitlementIsActive: Bool
    ) -> Bool {
        hasEntitlementRecord && !entitlementIsActive
    }

    func configureForLaunch() {
        guard !isConfigured else { return }

        guard let apiKey = Self.revenueCatAPIKey, Self.isUsableAPIKey(apiKey) else {
            errorMessage = "RevenueCat public SDK key is not configured."
            hasCompletedAccessCheck = true
            return
        }

        #if DEBUG
        Purchases.logLevel = .debug
        #endif

        Purchases.configure(withAPIKey: apiKey)
        Purchases.shared.delegate = self
        isConfigured = true
        AnalyticsService.shared.synchronizeRevenueCatIdentity()

        Task {
            await refreshCustomerInfo()
            await loadPaywallPackages()
        }
    }

    func refreshCustomerInfo() async {
        guard isConfigured else { return }
        isRefreshing = true
        defer {
            isRefreshing = false
            hasCompletedAccessCheck = true
        }

        do {
            updateCustomerInfo(try await Purchases.shared.customerInfo())
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func restorePurchases(source: KoalaPaywallContext.Source = .profile) async {
        guard isConfigured else {
            errorMessage = "Add the RevenueCat public SDK key before restoring purchases."
            AnalyticsService.shared.trackRestoreOutcome(
                outcome: "not_configured",
                source: source,
                isKoalaPlusActive: hasKoalaPlus
            )
            return
        }

        isRestoring = true
        defer { isRestoring = false }

        do {
            updateCustomerInfo(try await Purchases.shared.restorePurchases())
            unlockForcedFreeReplayIfEntitled()
            AnalyticsService.shared.trackRestoreOutcome(
                outcome: hasKoalaPlus ? "restored" : "no_active_entitlement",
                source: source,
                isKoalaPlusActive: hasKoalaPlus
            )
        } catch {
            errorMessage = error.localizedDescription
            AnalyticsService.shared.trackRestoreOutcome(
                outcome: "failed",
                source: source,
                isKoalaPlusActive: hasKoalaPlus
            )
        }
    }

    func updateAccountIdentity(_ accountUserID: UUID?) async {
        guard isConfigured, identifiedAccountUserID != accountUserID else { return }

        do {
            if let accountUserID {
                let result = try await Purchases.shared.logIn(accountUserID.uuidString.lowercased())
                updateCustomerInfo(result.customerInfo)
                identifiedAccountUserID = accountUserID
            } else if !Purchases.shared.isAnonymous {
                updateCustomerInfo(try await Purchases.shared.logOut())
                identifiedAccountUserID = nil
            }
        } catch {
            errorMessage = "Koala Plus could not update its account identity."
        }
    }

    func loadPaywallPackages() async {
        guard isConfigured else { return }
        guard !isLoadingPaywallPackages else { return }

        isLoadingPaywallPackages = true
        defer { isLoadingPaywallPackages = false }

        do {
            let offerings = try await Purchases.shared.offerings()
            // RevenueCat's current offering reflects remote Default Offering changes,
            // Targeting, and Experiments. The identifier is only a safe fallback.
            guard let offering = offerings.current ?? offerings.offering(identifier: Self.offeringID) else {
                currentOffering = nil
                paywallPackages = []
                errorMessage = "No RevenueCat offering is configured yet."
                return
            }

            currentOffering = offering
            let packages = Self.prioritizedPackages(from: offering)
            guard !packages.isEmpty else {
                paywallPackages = []
                errorMessage = "No weekly or annual Koala Plus subscriptions are attached to the default offering yet."
                return
            }

            paywallPackages = packages
            await refreshIntroductoryOfferEligibility(for: packages)
            errorMessage = nil
        } catch {
            currentOffering = nil
            paywallPackages = []
            introductoryOfferEligibleProductIDs = []
            errorMessage = error.localizedDescription
        }
    }

    func isIntroductoryOfferEligible(for package: Package) -> Bool {
        introductoryOfferEligibleProductIDs.contains(package.storeProduct.productIdentifier)
    }

    func purchase(_ package: Package, source: KoalaPaywallContext.Source) async {
        guard isConfigured else {
            errorMessage = "Add the RevenueCat public SDK key before purchasing Koala Plus."
            AnalyticsService.shared.trackPurchaseOutcome(
                outcome: "not_configured",
                productID: package.storeProduct.productIdentifier,
                packageID: package.identifier,
                source: source,
                isKoalaPlusActive: hasKoalaPlus
            )
            return
        }
        guard !isPurchasing else { return }

        isPurchasing = true
        defer { isPurchasing = false }

        do {
            let result = try await Purchases.shared.purchase(package: package)
            updateCustomerInfo(result.customerInfo)
            unlockForcedFreeReplayIfEntitled()
            if result.userCancelled {
                errorMessage = nil
            }
            let purchaseOutcome: String
            if result.userCancelled {
                purchaseOutcome = "cancelled"
            } else if result.transaction == nil {
                purchaseOutcome = "pending"
            } else {
                purchaseOutcome = "purchased"
            }
            AnalyticsService.shared.trackPurchaseOutcome(
                outcome: purchaseOutcome,
                productID: package.storeProduct.productIdentifier,
                packageID: package.identifier,
                source: source,
                isKoalaPlusActive: hasKoalaPlus
            )
        } catch {
            errorMessage = error.localizedDescription
            AnalyticsService.shared.trackPurchaseOutcome(
                outcome: "failed",
                productID: package.storeProduct.productIdentifier,
                packageID: package.identifier,
                source: source,
                isKoalaPlusActive: hasKoalaPlus
            )
        }
    }

    func trackCustomPaywallImpression(paywallID: String) {
        guard
            isConfigured,
            AnalyticsService.shared.hasAnalyticsConsent,
            !AppConfiguration.isUITest
        else { return }

        if let currentOffering {
            Purchases.shared.trackCustomPaywallImpression(
                CustomPaywallImpressionParams(paywallId: paywallID, offering: currentOffering)
            )
        } else {
            Purchases.shared.trackCustomPaywallImpression(
                CustomPaywallImpressionParams(paywallId: paywallID)
            )
        }
    }

    private func updateCustomerInfo(_ customerInfo: CustomerInfo) {
        self.customerInfo = customerInfo
        hasCompletedAccessCheck = true
        errorMessage = nil
    }

    /// `-KOALA_FORCE_FREE` is also used for hands-on onboarding replays on a
    /// subscribed development device. Keep the replay free until the tester
    /// explicitly purchases or restores, then honor the entitlement returned by
    /// RevenueCat so the real paywall-to-account transition can continue.
    private func unlockForcedFreeReplayIfEntitled() {
        guard
            Self.forceFreeForUITest,
            customerInfo?.entitlements[Self.entitlementID]?.isActive == true
        else {
            return
        }
        didUnlockForcedFreeReplay = true
    }

    private func refreshIntroductoryOfferEligibility(for packages: [Package]) async {
        introductoryOfferEligibleProductIDs = []

        for package in packages where package.storeProduct.introductoryDiscount != nil {
            let eligibility = await Purchases.shared.checkTrialOrIntroDiscountEligibility(
                product: package.storeProduct
            )
            if eligibility.isEligible {
                introductoryOfferEligibleProductIDs.insert(package.storeProduct.productIdentifier)
            }
        }
    }

    private static var revenueCatAPIKey: String? {
        if let value = Bundle.main.object(forInfoDictionaryKey: "REVENUECAT_API_KEY") as? String {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        return nil
    }

    private static func isUsableAPIKey(_ apiKey: String) -> Bool {
        #if DEBUG
        let hasSupportedPrefix = apiKey.hasPrefix("appl_") || apiKey.hasPrefix("test_")
        #else
        let hasSupportedPrefix = apiKey.hasPrefix("appl_")
        #endif

        return hasSupportedPrefix && !apiKey.contains("REPLACE")
    }

    private static func prioritizedPackages(from offering: Offering) -> [Package] {
        var packages: [Package] = []
        if let annual = offering.annual {
            packages.append(annual)
        }
        if let weekly = offering.weekly {
            packages.append(weekly)
        }

        let supportedProductIDs = Set([weeklyProductID, yearlyProductID])
        for package in offering.availablePackages where
            supportedProductIDs.contains(package.storeProduct.productIdentifier) &&
            !packages.contains(where: { $0.identifier == package.identifier }) {
            packages.append(package)
        }

        return packages
    }

    private static var forcePremiumForUITest: Bool {
        ProcessInfo.processInfo.arguments.contains("-KOALA_FORCE_PREMIUM")
    }

    private static var forceFreeForUITest: Bool {
        ProcessInfo.processInfo.arguments.contains("-KOALA_FORCE_FREE")
    }
}

extension SubscriptionStore: PurchasesDelegate {
    nonisolated func purchases(_ purchases: Purchases, receivedUpdated customerInfo: CustomerInfo) {
        Task { @MainActor [weak self] in
            self?.customerInfo = customerInfo
            self?.hasCompletedAccessCheck = true
            self?.errorMessage = nil
        }
    }
}
