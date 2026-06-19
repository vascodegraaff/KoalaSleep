import Foundation
import RevenueCat

@MainActor
final class SubscriptionStore: ObservableObject {
    @Published private(set) var offering: Offering?
    @Published private(set) var packages: [Package] = []
    @Published private(set) var customerInfo: CustomerInfo?
    @Published private(set) var isLoading = false
    @Published private(set) var isConfigured = false
    @Published var purchaseMessage: String?

    #if DEBUG
    @Published private(set) var debugPremiumEnabled = UserDefaults.standard.bool(forKey: "koala.debug-premium-enabled")
    #endif

    private let entitlementID: String
    private static var didConfigure = false

    init() {
        entitlementID = Bundle.main.object(forInfoDictionaryKey: "REVENUECAT_PREMIUM_ENTITLEMENT_ID") as? String ?? "premium"
        configureIfPossible()
        Task {
            await refresh()
        }
    }

    var hasPremium: Bool {
        #if DEBUG
        if debugPremiumEnabled {
            return true
        }
        #endif

        return customerInfo?.entitlements[entitlementID]?.isActive == true
    }

    var recommendedPackage: Package? {
        offering?.annual ?? offering?.monthly ?? packages.first
    }

    func refresh() async {
        guard isConfigured else {
            purchaseMessage = "Add your RevenueCat public SDK key in Info.plist to load live offerings."
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            let offerings = try await Purchases.shared.offerings()
            offering = offerings.current
            packages = offerings.current?.availablePackages ?? []
            customerInfo = try await Purchases.shared.customerInfo()
            purchaseMessage = packages.isEmpty ? "No RevenueCat offering packages are configured yet." : nil
        } catch {
            purchaseMessage = "Could not load RevenueCat offerings: \(error.localizedDescription)"
        }
    }

    func purchase(_ package: Package) async {
        guard isConfigured else {
            purchaseMessage = "RevenueCat is not configured yet."
            return
        }

        purchaseMessage = nil
        Purchases.shared.purchase(package: package) { [weak self] _, customerInfo, error, userCancelled in
            Task { @MainActor in
                guard let self else { return }
                if userCancelled {
                    return
                }
                if let error {
                    self.purchaseMessage = "Purchase failed: \(error.localizedDescription)"
                    return
                }
                self.customerInfo = customerInfo
                self.purchaseMessage = self.hasPremium ? "Koala Premium is active." : "Purchase completed, but premium entitlement is not active yet."
            }
        }
    }

    func restorePurchases() async {
        guard isConfigured else {
            purchaseMessage = "RevenueCat is not configured yet."
            return
        }

        purchaseMessage = nil
        Purchases.shared.restorePurchases { [weak self] customerInfo, error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    self.purchaseMessage = "Restore failed: \(error.localizedDescription)"
                    return
                }
                self.customerInfo = customerInfo
                self.purchaseMessage = self.hasPremium ? "Purchases restored." : "No active Koala Premium entitlement was found."
            }
        }
    }

    #if DEBUG
    func enableDebugPremium() {
        debugPremiumEnabled = true
        UserDefaults.standard.set(true, forKey: "koala.debug-premium-enabled")
        purchaseMessage = "Debug Premium is active for this simulator build."
    }

    func disableDebugPremium() {
        debugPremiumEnabled = false
        UserDefaults.standard.set(false, forKey: "koala.debug-premium-enabled")
        purchaseMessage = "Debug Premium disabled."
    }
    #endif

    private func configureIfPossible() {
        guard !Self.didConfigure else {
            isConfigured = true
            return
        }

        guard
            let apiKey = Bundle.main.object(forInfoDictionaryKey: "REVENUECAT_API_KEY") as? String,
            apiKey.hasPrefix("appl_"),
            !apiKey.contains("REPLACE")
        else {
            isConfigured = false
            return
        }

        #if DEBUG
        Purchases.logLevel = .debug
        #endif
        Purchases.configure(withAPIKey: apiKey, appUserID: nil)
        Self.didConfigure = true
        isConfigured = true
    }
}
