import SwiftUI

/// Semantic color roles for onboarding. Content models should describe meaning;
/// shared onboarding components decide how each role is rendered.
enum OnboardingAccentRole {
    case brand
    case guide
    case success
    case attention
    case danger

    var color: Color {
        switch self {
        case .brand:
            OnboardingTheme.brand
        case .guide:
            OnboardingTheme.guide
        case .success:
            OnboardingTheme.success
        case .attention:
            OnboardingTheme.attention
        case .danger:
            OnboardingTheme.danger
        }
    }
}

enum OnboardingTheme {
    static let canvas = KoalaTheme.gamifiedCanvas
    static let surface = KoalaTheme.cardSurface
    static let brand = KoalaTheme.iris
    static let guide = KoalaTheme.teal
    static let success = KoalaTheme.goodGreen
    static let attention = KoalaTheme.amber
    static let danger = KoalaTheme.coral

    static let standardPalette = OnboardingPalette(
        accent: brand,
        secondaryAccent: guide
    )

    static let successPalette = OnboardingPalette(
        accent: success,
        secondaryAccent: brand
    )

    static let lavenderPalette = OnboardingPalette(
        accent: brand,
        secondaryAccent: KoalaTheme.lavender
    )
}

struct OnboardingPalette {
    let accent: Color
    let secondaryAccent: Color
}
