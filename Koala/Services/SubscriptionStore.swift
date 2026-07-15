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
            return "Start with Koala Plus"
        case .advancedStats:
            return "Koala Plus"
        case .sleepHistory:
            return "Koala Plus"
        case .sleepSounds:
            return "Koala Plus"
        case .smartWake:
            return "Koala Plus"
        case .challenges:
            return "Koala Plus"
        }
    }

    var subtitle: String {
        switch self {
        case .onboarding:
            return "Koala Plus is available while premium features are being finalized."
        case .advancedStats:
            return "Premium features are being finalized."
        case .sleepHistory:
            return "Premium features are being finalized."
        case .sleepSounds:
            return "Premium features are being finalized."
        case .smartWake:
            return "Premium features are being finalized."
        case .challenges:
            return "Premium features are being finalized."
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
        case profile
        case feature
    }

    let id = UUID()
    var source: Source
    var feature: KoalaPlusFeature?

    var title: String {
        feature?.title ?? "Koala Plus"
    }

    var subtitle: String {
        feature?.subtitle ?? "Premium features are being finalized."
    }
}

@MainActor
final class PaywallCoordinator: ObservableObject {
    @Published var activePaywall: KoalaPaywallContext?

    func present(_ feature: KoalaPlusFeature? = nil, source: KoalaPaywallContext.Source = .feature) {
        activePaywall = KoalaPaywallContext(source: source, feature: feature)
    }

    func dismiss() {
        activePaywall = nil
    }
}

@MainActor
final class SubscriptionStore: NSObject, ObservableObject {
    static let entitlementID = "koala_plus"
    static let offeringID = "default"
    static let monthlyProductID = "koala_plus_monthly"
    static let yearlyProductID = "koala_plus_yearly"

    @Published private(set) var customerInfo: CustomerInfo?
    @Published private(set) var paywallPackages: [Package] = []
    @Published private(set) var trialEligibleProductIDs: Set<String> = []
    @Published private(set) var isConfigured = false
    @Published private(set) var isRefreshing = false
    @Published private(set) var isLoadingPaywallPackages = false
    @Published private(set) var isPurchasing = false
    @Published private(set) var isRestoring = false
    @Published var errorMessage: String?

    var hasKoalaPlus: Bool {
        if Self.forcePremiumForUITest { return true }
        if Self.forceFreeForUITest { return false }
        return customerInfo?.entitlements[Self.entitlementID]?.isActive == true
    }

    var statusLabel: String {
        if hasKoalaPlus { return "Active" }
        if isConfigured { return "Free" }
        return "Setup needed"
    }

    func configureForLaunch() {
        guard !isConfigured else { return }

        guard let apiKey = Self.revenueCatAPIKey, Self.isUsableAPIKey(apiKey) else {
            errorMessage = "RevenueCat public SDK key is not configured."
            return
        }

        #if DEBUG
        Purchases.logLevel = .debug
        #endif

        Purchases.configure(withAPIKey: apiKey)
        Purchases.shared.delegate = self
        isConfigured = true

        Task {
            await refreshCustomerInfo()
            await loadPaywallPackages()
        }
    }

    func refreshCustomerInfo() async {
        guard isConfigured else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        do {
            updateCustomerInfo(try await Purchases.shared.customerInfo())
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func restorePurchases() async {
        guard isConfigured else {
            errorMessage = "Add the RevenueCat public SDK key before restoring purchases."
            return
        }

        isRestoring = true
        defer { isRestoring = false }

        do {
            updateCustomerInfo(try await Purchases.shared.restorePurchases())
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadPaywallPackages() async {
        guard isConfigured else { return }
        guard !isLoadingPaywallPackages else { return }

        isLoadingPaywallPackages = true
        defer { isLoadingPaywallPackages = false }

        do {
            let offerings = try await Purchases.shared.offerings()
            guard let offering = offerings.offering(identifier: Self.offeringID) ?? offerings.current else {
                paywallPackages = []
                errorMessage = "No RevenueCat offering is configured yet."
                return
            }

            let packages = Self.prioritizedPackages(from: offering)
            guard !packages.isEmpty else {
                paywallPackages = []
                errorMessage = "No Koala Plus subscriptions are attached to the default offering yet."
                return
            }

            paywallPackages = packages
            await refreshTrialEligibility(for: packages)
            errorMessage = nil
        } catch {
            paywallPackages = []
            trialEligibleProductIDs = []
            errorMessage = error.localizedDescription
        }
    }

    func isTrialEligible(for package: Package) -> Bool {
        trialEligibleProductIDs.contains(package.storeProduct.productIdentifier)
    }

    func purchase(_ package: Package) async {
        guard isConfigured else {
            errorMessage = "Add the RevenueCat public SDK key before purchasing Koala Plus."
            return
        }
        guard !isPurchasing else { return }

        isPurchasing = true
        defer { isPurchasing = false }

        do {
            let result = try await Purchases.shared.purchase(package: package)
            updateCustomerInfo(result.customerInfo)
            if result.userCancelled {
                errorMessage = nil
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func updateCustomerInfo(_ customerInfo: CustomerInfo) {
        self.customerInfo = customerInfo
        errorMessage = nil
    }

    private func refreshTrialEligibility(for packages: [Package]) async {
        trialEligibleProductIDs = []

        guard let annual = packages.first(where: { package in
            let productID = package.storeProduct.productIdentifier.lowercased()
            return package.packageType == .annual || productID.contains("annual") || productID.contains("year")
        }),
        annual.storeProduct.introductoryDiscount?.paymentMode == .freeTrial
        else {
            return
        }

        let eligibility = await Purchases.shared.checkTrialOrIntroDiscountEligibility(product: annual.storeProduct)
        if eligibility.isEligible {
            trialEligibleProductIDs.insert(annual.storeProduct.productIdentifier)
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
        apiKey.hasPrefix("appl_") && !apiKey.contains("REPLACE")
    }

    private static func prioritizedPackages(from offering: Offering) -> [Package] {
        var packages: [Package] = []
        if let annual = offering.annual {
            packages.append(annual)
        }
        if let monthly = offering.monthly {
            packages.append(monthly)
        }

        for package in offering.availablePackages where !packages.contains(where: { $0.identifier == package.identifier }) {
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
            self?.errorMessage = nil
        }
    }
}
