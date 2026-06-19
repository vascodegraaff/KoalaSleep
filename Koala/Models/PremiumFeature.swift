import Foundation

enum PremiumFeature: String, CaseIterable, Identifiable {
    case all
    case fullSoundLibrary
    case advancedTrends
    case guidedPlans
    case friendCircles

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "Koala Premium"
        case .fullSoundLibrary: "Full sound library"
        case .advancedTrends: "Advanced sleep trends"
        case .guidedPlans: "Guided sleep plans"
        case .friendCircles: "Friend circles"
        }
    }

    var subtitle: String {
        switch self {
        case .all: "Unlock deeper sleep insights, calming sounds, guided habits, and social accountability as Koala grows."
        case .fullSoundLibrary: "Wind down with every sleep soundscape and future audio pack."
        case .advancedTrends: "See richer patterns across quality, wake-ups, sleep signals, and future REM-stage data."
        case .guidedPlans: "Follow gentle multi-night plans for consistency, wind-down, and morning light."
        case .friendCircles: "Share routine progress with close friends when social features launch."
        }
    }

    var symbol: String {
        switch self {
        case .all: "sparkles"
        case .fullSoundLibrary: "speaker.wave.2.fill"
        case .advancedTrends: "chart.xyaxis.line"
        case .guidedPlans: "checklist.checked"
        case .friendCircles: "person.2.fill"
        }
    }

    static let paywallBenefits = [
        "Full soundscape library",
        "Advanced weekly sleep trends",
        "Guided 7-night habit plans",
        "Future REM and sleep-stage insights",
        "Friend accountability features when ready"
    ]
}
