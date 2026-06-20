import SwiftUI

enum KoalaTheme {
    static let background = Color(red: 0.055, green: 0.061, blue: 0.075)
    static let elevated = Color(red: 0.105, green: 0.113, blue: 0.135)
    static let surface = Color(red: 0.143, green: 0.149, blue: 0.176)
    static let border = Color.white.opacity(0.09)
    static let primaryText = Color(red: 0.95, green: 0.96, blue: 0.95)
    static let secondaryText = Color(red: 0.69, green: 0.72, blue: 0.75)
    static let mutedText = Color(red: 0.48, green: 0.51, blue: 0.56)

    static let teal = Color(red: 0.37, green: 0.78, blue: 0.76)
    static let lavender = Color(red: 0.58, green: 0.55, blue: 0.88)
    static let amber = Color(red: 0.95, green: 0.68, blue: 0.34)
    static let coral = Color(red: 0.93, green: 0.43, blue: 0.36)
    static let rose = Color(red: 0.92, green: 0.42, blue: 0.58)
    static let moss = Color(red: 0.48, green: 0.74, blue: 0.42)
    static let sky = Color(red: 0.39, green: 0.66, blue: 0.92)
    static let plum = Color(red: 0.70, green: 0.46, blue: 0.82)
    static let gold = Color(red: 0.98, green: 0.82, blue: 0.30)

    static let sleepGradient = LinearGradient(
        colors: [KoalaTheme.lavender, KoalaTheme.teal, KoalaTheme.moss],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    // MARK: - Home ("Koala Sleep Home") design palette

    static let night = Color(hex: 0x232856)          // body background
    static let nightDeep = Color(hex: 0x0c1030)      // hero top
    static let nightMid = Color(hex: 0x2e336e)       // hero bottom / mascot row
    static let starGlow = Color(hex: 0xcdd6ff)

    static let cardSurface = Color.white
    static let ink = Color(hex: 0x1b1d2a)            // primary card text
    static let inkMuted = Color(hex: 0x9aa0ad)       // card labels
    static let inkSub = Color(hex: 0x6b7080)         // card secondary text
    static let cardTrack = Color(hex: 0xeef0f4)      // bar/ring track

    static let iris = Color(hex: 0x7c6cf0)           // CTA + time-asleep ring
    static let goodGreen = Color(hex: 0x2bb673)      // score ring + positive delta
    static let heart = Color(hex: 0xff5a6e)

    static let deepBar = Color(hex: 0x4f5bd5)
    static let remBar = Color(hex: 0x8b5cf6)
    static let lightBar = Color(hex: 0x5ec5e8)
    static let awakeBar = Color(hex: 0xef6ea3)        // sleep-stage timeline "Awake" lane

    static let homeHeroGradient = LinearGradient(
        colors: [
            Color(hex: 0x0c1030),
            Color(hex: 0x1b2154),
            Color(hex: 0x3a3f86),
            Color(hex: 0x2e336e)
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    /// Green backdrop shared by the Challenges board (matches the in-app challenge palette).
    static let challengeGreenGradient = LinearGradient(
        colors: [Color(hex: 0x4bad63), Color(hex: 0x3fa85c), Color(hex: 0x2f8552)],
        startPoint: .top,
        endPoint: .bottom
    )

    /// Night gradient shared by onboarding, the splash, and the redesigned editor sheets.
    static let nightSheetGradient = LinearGradient(
        colors: [nightDeep, nightMid, background],
        startPoint: .top,
        endPoint: .bottom
    )
}

extension Color {
    init(hex: UInt, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

struct PanelStyle: ViewModifier {
    var radius: CGFloat = 22

    func body(content: Content) -> some View {
        content
            .background(KoalaTheme.elevated)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(KoalaTheme.border, lineWidth: 1)
            }
    }
}

extension View {
    func koalaPanel(radius: CGFloat = 22) -> some View {
        modifier(PanelStyle(radius: radius))
    }
}
