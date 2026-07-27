import SwiftUI

/// Full-bleed, non-interactive backdrop for the sleep experience.
///
/// The active session uses the illustrated night landscape while alarm and morning
/// retain lightweight gradients suited to their changing foreground content.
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
        GeometryReader { geometry in
            background(size: geometry.size)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func background(size: CGSize) -> some View {
        switch variant {
        case .active:
            Image("SleepTrackingNightLandscape")
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: size.height)
                .clipped()
                .overlay {
                    LinearGradient(
                        stops: [
                            .init(color: KoalaTheme.nightDeep.opacity(0.12), location: 0),
                            .init(color: .clear, location: 0.46),
                            .init(color: KoalaTheme.nightDeep.opacity(0.22), location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }

        case .alarm, .morning:
            LinearGradient(
                colors: gradientColors,
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: size.width, height: size.height)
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
        }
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
