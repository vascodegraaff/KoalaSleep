import Foundation
import Mixpanel
@preconcurrency import RevenueCat

private enum AnalyticsConsentStatus: String {
    case unknown
    case accepted
    case declined
}

@MainActor
final class AnalyticsService {
    static let shared = AnalyticsService()

    private struct PendingEvent {
        let name: String
        let properties: Properties
    }

    private let defaults: UserDefaults
    private let consentKey = "koala.analytics-consent.v1"
    private var isConfigured = false
    private var pendingEvents: [PendingEvent] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var shouldRequestConsentPrompt: Bool {
        AppConfiguration.analyticsConsentSnapshot
            || (consentStatus == .unknown && !AppConfiguration.isUITest)
    }

    var hasAnalyticsConsent: Bool {
        consentStatus == .accepted && !AppConfiguration.isUITest
    }

    func configureForLaunch() {
        guard !isConfigured else { return }
        guard let token = Self.projectToken else {
            #if DEBUG
            print("Mixpanel project token is not configured; analytics are disabled.")
            #endif
            return
        }

        let launchConsentStatus = consentStatus
        let mixpanel = Mixpanel.initialize(
            token: token,
            trackAutomaticEvents: false,
            optOutTrackingByDefault: launchConsentStatus != .accepted,
            superProperties: commonSuperProperties()
        )
        mixpanel.useIPAddressForGeoLocation = false
        isConfigured = true

        switch launchConsentStatus {
        case .accepted:
            optInIfNeeded(source: "stored_consent")
            flushPendingEvents()
        case .declined, .unknown:
            optOutIfNeeded()
        }
        synchronizeRevenueCatIdentity()
    }

    func setAnalyticsConsent(granted: Bool) {
        configureForLaunch()
        consentStatus = granted ? .accepted : .declined

        if granted {
            optIn(source: "consent_prompt")
            flushPendingEvents()
        } else {
            pendingEvents.removeAll()
            optOut()
        }
        synchronizeRevenueCatIdentity()
    }

    func synchronizeRevenueCatIdentity() {
        guard Purchases.isConfigured else { return }

        let mixpanelDistinctID: String?
        if hasAnalyticsConsent, isConfigured {
            mixpanelDistinctID = Mixpanel.mainInstance().getDistinctId()
        } else {
            mixpanelDistinctID = nil
        }
        Purchases.shared.attribution.setMixpanelDistinctID(mixpanelDistinctID)
    }

    func trackOnboardingStarted(stepCount: Int) {
        track(event: "onboarding_started", properties: [
            "step_count": stepCount
        ])
    }

    func trackOnboardingStepViewed(name: String, index: Int, count: Int) {
        track(event: "onboarding_step_viewed", properties: stepProperties(
            name: name,
            index: index,
            count: count
        ))
    }

    func trackOnboardingStepCompleted(name: String, index: Int, count: Int) {
        track(event: "onboarding_step_completed", properties: stepProperties(
            name: name,
            index: index,
            count: count
        ))
    }

    func trackOnboardingCompleted(stepCount: Int, isKoalaPlusActive: Bool) {
        track(event: "onboarding_completed", properties: [
            "step_count": stepCount,
            "koala_plus_active": isKoalaPlusActive
        ])
    }

    /// Attribution is deliberately category-only. Never attach free-text "Other" detail.
    /// Gender is optional and is included only on this consent-gated event so it
    /// does not become a persistent property on unrelated product analytics.
    func trackOnboardingAttribution(
        source: OnboardingAttributionSource?,
        gender: OnboardingGender?
    ) {
        track(event: "onboarding_attribution_selected", properties: [
            "source": source?.rawValue ?? "skipped",
            "gender": gender?.rawValue ?? "skipped"
        ])
    }

    func trackPaywallViewed(source: KoalaPaywallContext.Source, feature: KoalaPlusFeature?) {
        var properties: Properties = [
            "source": source.rawValue
        ]
        if let feature {
            properties["feature"] = feature.rawValue
        }
        track(event: "paywall_viewed", properties: properties)
    }

    func trackPurchaseOutcome(
        outcome: String,
        productID: String,
        packageID: String,
        source: KoalaPaywallContext.Source,
        isKoalaPlusActive: Bool
    ) {
        track(event: "purchase_outcome", properties: [
            "outcome": outcome,
            "product_id": productID,
            "package_id": packageID,
            "source": source.rawValue,
            "koala_plus_active": isKoalaPlusActive
        ])
    }

    func trackRestoreOutcome(
        outcome: String,
        source: KoalaPaywallContext.Source,
        isKoalaPlusActive: Bool
    ) {
        track(event: "restore_outcome", properties: [
            "outcome": outcome,
            "source": source.rawValue,
            "koala_plus_active": isKoalaPlusActive
        ])
    }

    /// Records only meaningful, successfully applied alarm schedules. Exact times,
    /// dates, weekday names, labels, and alarm identifiers are deliberately excluded.
    func trackAlarmSet(alarm: WakeAlarm, previousAlarm: WakeAlarm?) {
        guard alarm.isEnabled else { return }

        let action: String
        if previousAlarm == nil {
            action = "created"
        } else if previousAlarm?.isEnabled == false {
            action = "enabled"
        } else if previousAlarm?.schedule != alarm.schedule {
            action = "schedule_updated"
        } else {
            return
        }

        let scheduleType: String
        let scheduledDayCount: Int
        switch alarm.schedule {
        case .oneTime:
            scheduleType = "one_time"
            scheduledDayCount = 1
        case .repeating(let schedule):
            scheduleType = "repeating"
            scheduledDayCount = schedule.weekdays.count
        }

        track(event: "alarm_set", properties: [
            "action": action,
            "schedule_type": scheduleType,
            "scheduled_day_count": scheduledDayCount
        ])
    }

    private var consentStatus: AnalyticsConsentStatus {
        get {
            guard let rawValue = defaults.string(forKey: consentKey) else { return .unknown }
            return AnalyticsConsentStatus(rawValue: rawValue) ?? .unknown
        }
        set {
            defaults.set(newValue.rawValue, forKey: consentKey)
        }
    }

    private static var projectToken: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "MIXPANEL_PROJECT_TOKEN") as? String else {
            return nil
        }

        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("$("), !trimmed.contains("REPLACE") else {
            return nil
        }
        return trimmed
    }

    private func track(event: String, properties: Properties) {
        guard !AppConfiguration.isUITest else { return }
        configureForLaunch()

        switch consentStatus {
        case .accepted:
            send(event: event, properties: properties)
        case .unknown:
            if pendingEvents.count < 64 {
                pendingEvents.append(PendingEvent(name: event, properties: properties))
            }
        case .declined:
            break
        }
    }

    private func send(event: String, properties: Properties) {
        guard isConfigured else { return }
        Mixpanel.mainInstance().track(event: event, properties: properties)
        #if DEBUG
        Mixpanel.mainInstance().flush()
        #endif
    }

    private func flushPendingEvents() {
        guard isConfigured, consentStatus == .accepted else { return }
        let events = pendingEvents
        pendingEvents.removeAll()
        for event in events {
            send(event: event.name, properties: event.properties)
        }
    }

    private func optInIfNeeded(source: String) {
        guard isConfigured else { return }
        guard Mixpanel.mainInstance().hasOptedOutTracking() else {
            Mixpanel.mainInstance().registerSuperProperties(commonSuperProperties())
            return
        }
        optIn(source: source)
    }

    private func optIn(source: String) {
        guard isConfigured else { return }
        let mixpanel = Mixpanel.mainInstance()
        mixpanel.optInTracking(properties: [
            "platform": "ios",
            "source": source
        ])
        // Mixpanel serializes both calls on its tracking queue. Register after opt-in so
        // the SDK does not discard these properties while its persisted opt-out flag is set.
        mixpanel.registerSuperProperties(commonSuperProperties())
    }

    private func optOutIfNeeded() {
        guard isConfigured, !Mixpanel.mainInstance().hasOptedOutTracking() else { return }
        optOut()
    }

    private func optOut() {
        guard isConfigured else { return }
        Mixpanel.mainInstance().optOutTracking()
    }

    private func stepProperties(name: String, index: Int, count: Int) -> Properties {
        [
            "step_name": name,
            "step_index": index,
            "step_count": count
        ]
    }

    private func commonSuperProperties() -> Properties {
        var properties: Properties = [
            "platform": "ios",
            "app_environment": Self.appEnvironment
        ]

        if let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            properties["app_version"] = appVersion
        }
        if let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String {
            properties["build_number"] = buildNumber
        }

        return properties
    }

    private static var appEnvironment: String {
        #if DEBUG
        return "debug"
        #else
        return "release"
        #endif
    }
}

@MainActor
final class AnalyticsConsentController: ObservableObject {
    @Published var shouldShowPrompt = false
    @Published private(set) var hasGrantedConsent: Bool

    private let analytics: AnalyticsService

    init(analytics: AnalyticsService = .shared) {
        self.analytics = analytics
        self.hasGrantedConsent = analytics.hasAnalyticsConsent
    }

    func prepareForLaunch() {
        shouldShowPrompt = analytics.shouldRequestConsentPrompt
        hasGrantedConsent = analytics.hasAnalyticsConsent
    }

    func accept() {
        analytics.setAnalyticsConsent(granted: true)
        hasGrantedConsent = true
        shouldShowPrompt = false
    }

    func decline() {
        analytics.setAnalyticsConsent(granted: false)
        hasGrantedConsent = false
        shouldShowPrompt = false
    }
}
