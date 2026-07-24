import SwiftUI

/// Full-bleed, non-interactive backdrop for the sleep experience.
///
/// This deliberately contains no animated or branded artwork. It keeps the active,
/// alarm, and morning surfaces in the shared Koala night palette while allowing a
/// future illustration layer to be composed above it without changing screen layout.
struct SleepTrackingBackground: View {
    enum Variant: CaseIterable {
        case active
        case alarm
        case morning

        /// Use these companion colors for content placed directly over the background.
        var primaryForeground: Color {
            switch self {
            case .active, .alarm:
                KoalaTheme.primaryText
            case .morning:
                KoalaTheme.ink
            }
        }

        var secondaryForeground: Color {
            switch self {
            case .active, .alarm:
                KoalaTheme.starGlow
            case .morning:
                KoalaTheme.inkSub
            }
        }
    }

    let variant: Variant

    init(_ variant: Variant) {
        self.variant = variant
    }

    var body: some View {
        LinearGradient(
            colors: gradientColors,
            startPoint: .top,
            endPoint: .bottom
        )
        .overlay(alignment: .topTrailing) {
            Circle()
                .fill(highlight)
                .frame(width: 300, height: 300)
                .blur(radius: 24)
                .offset(x: 100, y: -92)
                .accessibilityHidden(true)
        }
        .overlay(alignment: .bottomLeading) {
            Circle()
                .fill(bottomGlow)
                .frame(width: 350, height: 350)
                .blur(radius: 34)
                .offset(x: -126, y: 154)
                .accessibilityHidden(true)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private var gradientColors: [Color] {
        switch variant {
        case .active:
            [KoalaTheme.nightDeep, KoalaTheme.nightMid, KoalaTheme.background]
        case .alarm:
            [KoalaTheme.nightDeep, KoalaTheme.nightMid, KoalaTheme.sky.opacity(0.78)]
        case .morning:
            [KoalaTheme.cardSurface, KoalaTheme.starGlow.opacity(0.82), KoalaTheme.lavender.opacity(0.46)]
        }
    }

    private var highlight: RadialGradient {
        switch variant {
        case .active:
            RadialGradient(
                colors: [KoalaTheme.lavender.opacity(0.22), .clear],
                center: .center,
                startRadius: 1,
                endRadius: 150
            )
        case .alarm:
            RadialGradient(
                colors: [KoalaTheme.starGlow.opacity(0.30), .clear],
                center: .center,
                startRadius: 1,
                endRadius: 150
            )
        case .morning:
            RadialGradient(
                colors: [KoalaTheme.cardSurface.opacity(0.94), .clear],
                center: .center,
                startRadius: 1,
                endRadius: 150
            )
        }
    }

    private var bottomGlow: RadialGradient {
        switch variant {
        case .active:
            RadialGradient(
                colors: [KoalaTheme.iris.opacity(0.18), .clear],
                center: .center,
                startRadius: 1,
                endRadius: 175
            )
        case .alarm:
            RadialGradient(
                colors: [KoalaTheme.sky.opacity(0.34), .clear],
                center: .center,
                startRadius: 1,
                endRadius: 175
            )
        case .morning:
            RadialGradient(
                colors: [KoalaTheme.lavender.opacity(0.28), .clear],
                center: .center,
                startRadius: 1,
                endRadius: 175
            )
        }
    }
}

#Preview("Active sleep") {
    SleepTrackingBackground(.active)
}

#Preview("Alarm") {
    SleepTrackingBackground(.alarm)
}

#Preview("Morning summary") {
    SleepTrackingBackground(.morning)
}
