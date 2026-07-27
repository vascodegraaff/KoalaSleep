import SwiftUI
import UIKit

/// The only two text families used by KoalaSleep.
///
/// Bricolage Grotesque is reserved for large, expressive brand moments.
/// Work Sans owns all reading, controls, navigation, metadata, and metrics.
enum KoalaTypographyRole: Equatable {
    case automatic
    case display
    case body
}

/// Semantic roles for new UI. Existing fixed-size layouts can continue using
/// `KoalaTypography.system` while they are moved to these tokens incrementally.
enum KoalaTextStyle {
    case displayHero
    case displayTitle
    case displaySheet
    case sectionTitle
    case cardTitle
    case question
    case body
    case bodyEmphasis
    case supporting
    case control
    case label
    case caption
    case metricLarge
    case metricCompact
    case metricLabel
}

enum KoalaTypography {
    static let displayFamilyName = "Bricolage Grotesque"
    static let bodyFamilyName = "Work Sans"

    private static let displayPostScriptName = "BricolageGrotesqueKoala-ExtraBold"
    private static let bodyPostScriptName = "WorkSansKoala-Regular"
    private static let bodyEmphasisPostScriptName = "WorkSansKoala-SemiBold"

    static func verifyFontsAreRegistered() {
        let requiredNames = [
            displayPostScriptName,
            bodyPostScriptName,
            bodyEmphasisPostScriptName,
        ]
        let missingNames = requiredNames.filter {
            UIFont(name: $0, size: 17) == nil
        }
        if !missingNames.isEmpty {
            print("Koala typography fonts still registering: \(missingNames.joined(separator: ", "))")
        }
    }

    @MainActor
    static func configureUIKitAppearance() {
        let navigationFont = uiFont(size: 17, weight: .semibold)
        let largeNavigationFont = uiFont(size: 34, weight: .semibold)
        UINavigationBar.appearance().titleTextAttributes = [
            .font: navigationFont,
        ]
        UINavigationBar.appearance().largeTitleTextAttributes = [
            .font: largeNavigationFont,
        ]

        let tabFont = uiFont(size: 11, weight: .semibold)
        UITabBarItem.appearance().setTitleTextAttributes(
            [.font: tabFont],
            for: .normal
        )
        UITabBarItem.appearance().setTitleTextAttributes(
            [.font: tabFont],
            for: .selected
        )

        let segmentedFont = uiFont(size: 13, weight: .semibold)
        UISegmentedControl.appearance().setTitleTextAttributes(
            [.font: segmentedFont],
            for: .normal
        )
        UISegmentedControl.appearance().setTitleTextAttributes(
            [.font: segmentedFont],
            for: .selected
        )
    }

    static func system(
        size: CGFloat,
        weight: Font.Weight = .regular,
        design _: Font.Design = .default,
        role: KoalaTypographyRole = .automatic
    ) -> Font {
        font(size: size, relativeTo: nil, weight: weight, role: role)
    }

    /// SF Symbols are artwork rather than text and retain the system symbol font.
    static func symbol(
        size: CGFloat,
        weight: Font.Weight = .regular
    ) -> Font {
        .system(size: size, weight: weight)
    }

    static func system(
        _ style: Font.TextStyle,
        design _: Font.Design = .default,
        weight: Font.Weight = .regular,
        role: KoalaTypographyRole = .automatic
    ) -> Font {
        font(
            size: pointSize(for: style),
            relativeTo: style,
            weight: weight,
            role: role
        )
    }

    static func style(
        _ style: Font.TextStyle,
        weight: Font.Weight = .regular,
        role: KoalaTypographyRole = .automatic
    ) -> Font {
        font(
            size: pointSize(for: style),
            relativeTo: style,
            weight: weight,
            role: role
        )
    }

    static func textStyle(_ token: KoalaTextStyle) -> Font {
        switch token {
        case .displayHero:
            system(size: 42, weight: .black, role: .display)
        case .displayTitle:
            system(size: 34, weight: .black, role: .display)
        case .displaySheet:
            system(size: 30, weight: .black, role: .display)
        case .sectionTitle:
            style(.title2, weight: .semibold, role: .body)
        case .cardTitle:
            style(.headline, weight: .semibold, role: .body)
        case .question:
            style(.title3, weight: .semibold, role: .body)
        case .body:
            style(.body, role: .body)
        case .bodyEmphasis:
            style(.body, weight: .semibold, role: .body)
        case .supporting:
            style(.subheadline, role: .body)
        case .control:
            style(.headline, weight: .semibold, role: .body)
        case .label:
            style(.caption, weight: .semibold, role: .body)
        case .caption:
            style(.caption, role: .body)
        case .metricLarge:
            system(size: 48, weight: .semibold, role: .body)
        case .metricCompact:
            style(.title2, weight: .semibold, role: .body)
        case .metricLabel:
            style(.caption, weight: .medium, role: .body)
        }
    }

    /// Compatibility bridge for already-reviewed layouts that supplied their
    /// previous font name explicitly. The old name is deliberately ignored.
    static func replacingCustom(
        _: String,
        size: CGFloat,
        relativeTo style: Font.TextStyle,
        weight: Font.Weight,
        role: KoalaTypographyRole = .automatic
    ) -> Font {
        font(size: size, relativeTo: style, weight: weight, role: role)
    }

    static func uiFont(
        size: CGFloat,
        weight: Font.Weight = .regular,
        role: KoalaTypographyRole = .body
    ) -> UIFont {
        UIFont(
            name: postScriptName(size: size, weight: weight, role: role),
            size: size
        ) ?? .systemFont(ofSize: size, weight: uiKitWeight(for: weight))
    }

    private static func font(
        size: CGFloat,
        relativeTo style: Font.TextStyle?,
        weight: Font.Weight,
        role: KoalaTypographyRole
    ) -> Font {
        let name = postScriptName(size: size, weight: weight, role: role)
        if let style {
            return Font.custom(name, size: size, relativeTo: style)
        }
        return Font.custom(name, size: size)
    }

    private static func postScriptName(
        size: CGFloat,
        weight: Font.Weight,
        role: KoalaTypographyRole
    ) -> String {
        if role == .display, size >= 28 {
            return displayPostScriptName
        }
        return usesEmphasisFace(weight)
            ? bodyEmphasisPostScriptName
            : bodyPostScriptName
    }

    private static func usesEmphasisFace(_ weight: Font.Weight) -> Bool {
        weight == .semibold
            || weight == .bold
            || weight == .heavy
            || weight == .black
    }

    private static func uiKitWeight(for weight: Font.Weight) -> UIFont.Weight {
        if weight == .black { return .black }
        if weight == .heavy { return .heavy }
        if weight == .bold { return .bold }
        if weight == .semibold { return .semibold }
        if weight == .medium { return .medium }
        if weight == .light { return .light }
        if weight == .thin { return .thin }
        if weight == .ultraLight { return .ultraLight }
        return .regular
    }

    private static func pointSize(for style: Font.TextStyle) -> CGFloat {
        if style == .largeTitle { return 34 }
        if style == .title { return 28 }
        if style == .title2 { return 22 }
        if style == .title3 { return 20 }
        if style == .headline { return 17 }
        if style == .body { return 17 }
        if style == .callout { return 16 }
        if style == .subheadline { return 15 }
        if style == .footnote { return 13 }
        if style == .caption { return 12 }
        return 11
    }
}

extension View {
    func koalaTextStyle(_ style: KoalaTextStyle) -> some View {
        font(KoalaTypography.textStyle(style))
    }
}
