import SwiftUI

enum KoalaTypographyRole {
    case display
    case body
}

/// Semantic font helpers used by Home while preserving the shipping typefaces.
enum KoalaTypography {
    static func system(
        size: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        role: KoalaTypographyRole = .body
    ) -> Font {
        .system(size: size, weight: weight, design: design)
    }

    static func style(
        _ style: Font.TextStyle,
        weight: Font.Weight = .regular,
        role: KoalaTypographyRole = .body
    ) -> Font {
        Font.system(style).weight(weight)
    }

    static func replacingCustom(
        _ shippingName: String,
        size: CGFloat,
        relativeTo style: Font.TextStyle,
        weight: Font.Weight,
        role: KoalaTypographyRole = .body
    ) -> Font {
        Font.custom(shippingName, size: size, relativeTo: style)
    }
}
