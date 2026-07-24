import SwiftUI

/// Decorative mission canvas that keeps the functional camera UI in the foreground.
///
/// `KoalaCharacter` is a temporary, existing-app baseline. Replace that single asset
/// name when the mission-specific normal, recovery, and success artwork is approved.
/// The backdrop intentionally owns no animation so Reduce Motion and static captures
/// get the same predictable layout.
struct MissionKoalaBackdrop: View {
    enum Variant: CaseIterable {
        case camera
        case recovery
        case success
    }

    let variant: Variant

    init(_ variant: Variant = .camera) {
        self.variant = variant
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                canvas

                ambientGlow(in: geometry.size)

                mascot(in: geometry.size)
                    .padding(.bottom, max(geometry.safeAreaInsets.bottom + 2, 12))

                // The center lane holds the target prompt, camera, guidance cards,
                // and primary actions. A quiet wash prevents decorative color from
                // reducing contrast if the mission layout grows on wider devices.
                centerReadabilityWash
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var canvas: LinearGradient {
        LinearGradient(
            colors: [
                Color(hex: 0xF8F8FB),
                accent.opacity(0.10),
                Color(hex: 0xF4F5F8),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private func ambientGlow(in size: CGSize) -> some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [accent.opacity(0.22), accent.opacity(0)],
                    center: .center,
                    startRadius: 1,
                    endRadius: min(size.width * 0.48, 190)
                )
            )
            .frame(
                width: min(max(size.width * 0.9, 280), 430),
                height: min(max(size.width * 0.9, 280), 430)
            )
            .blur(radius: 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: glowAlignment)
            .offset(x: glowOffset.width, y: glowOffset.height)
    }

    private func mascot(in size: CGSize) -> some View {
        Image("KoalaCharacter")
            .resizable()
            .scaledToFit()
            .frame(width: min(max(size.width * 0.28, 96), 132))
            .opacity(mascotOpacity)
            .shadow(color: accent.opacity(0.18), radius: 16, y: 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: mascotAlignment)
            .offset(x: mascotOffset.width, y: mascotOffset.height)
    }

    private var centerReadabilityWash: LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(0),
                Color.white.opacity(0.34),
                Color.white.opacity(0.34),
                Color.white.opacity(0),
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private var accent: Color {
        switch variant {
        case .camera:
            KoalaTheme.iris
        case .recovery:
            KoalaTheme.amber
        case .success:
            KoalaTheme.goodGreen
        }
    }

    private var mascotAlignment: Alignment {
        switch variant {
        case .camera, .recovery:
            .bottomLeading
        case .success:
            .bottomTrailing
        }
    }

    private var mascotOffset: CGSize {
        switch variant {
        case .camera:
            CGSize(width: -24, height: 16)
        case .recovery:
            CGSize(width: -30, height: 18)
        case .success:
            CGSize(width: 26, height: 12)
        }
    }

    private var mascotOpacity: Double {
        switch variant {
        case .camera:
            0.76
        case .recovery:
            0.68
        case .success:
            0.88
        }
    }

    private var glowAlignment: Alignment {
        switch variant {
        case .camera, .recovery:
            .bottomLeading
        case .success:
            .bottomTrailing
        }
    }

    private var glowOffset: CGSize {
        switch variant {
        case .camera:
            CGSize(width: -110, height: 118)
        case .recovery:
            CGSize(width: -102, height: 126)
        case .success:
            CGSize(width: 108, height: 116)
        }
    }
}

#Preview("Camera mission") {
    MissionKoalaBackdrop(.camera)
}

#Preview("Recovery guidance") {
    MissionKoalaBackdrop(.recovery)
}

#Preview("Quest success") {
    MissionKoalaBackdrop(.success)
}
