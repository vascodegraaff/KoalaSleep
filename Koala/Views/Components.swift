import SwiftUI
import UIKit

/// Lightweight haptic helpers used for key tactile moments (start sleep, end-session swipe).
@MainActor
enum Haptics {
    private static let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private static let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private static let heavyImpact = UIImpactFeedbackGenerator(style: .heavy)
    private static let softImpact = UIImpactFeedbackGenerator(style: .soft)
    private static let rigidImpact = UIImpactFeedbackGenerator(style: .rigid)

    static func prepare(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .medium) {
        generator(for: style).prepare()
    }

    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .medium) {
        let generator = generator(for: style)
        generator.impactOccurred(intensity: 1)
        generator.prepare()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private static func generator(
        for style: UIImpactFeedbackGenerator.FeedbackStyle
    ) -> UIImpactFeedbackGenerator {
        switch style {
        case .light:
            lightImpact
        case .medium:
            mediumImpact
        case .heavy:
            heavyImpact
        case .soft:
            softImpact
        case .rigid:
            rigidImpact
        @unknown default:
            mediumImpact
        }
    }
}

extension View {
    /// Applies iOS 26 Liquid Glass when available, with a clean translucent
    /// fallback on iOS 18. `tint` produces a filled/tinted surface (CTAs, selected
    /// chips); no tint produces a frosted container.
    @ViewBuilder
    func koalaGlass<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(makeKoalaGlass(tint: tint, interactive: interactive), in: shape)
        } else if let tint {
            self.background(tint, in: shape)
        } else {
            self
                .background(Color.white.opacity(0.08), in: shape)
                .overlay { shape.stroke(Color.white.opacity(0.12), lineWidth: 1) }
        }
    }
}

@available(iOS 26.0, *)
private func makeKoalaGlass(tint: Color?, interactive: Bool) -> Glass {
    var glass: Glass = .regular
    if let tint { glass = glass.tint(tint) }
    if interactive { glass = glass.interactive() }
    return glass
}

/// Keeps a complete onboarding page inside the available vertical space without
/// introducing a vertical scroll gesture. Content lays out at the device width
/// first and is uniformly reduced only when its natural height is too tall.
struct OnboardingVerticalFit<Content: View>: View {
    private let content: Content

    @State private var naturalHeight: CGFloat = 0

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        GeometryReader { proxy in
            let availableHeight = max(proxy.size.height, 1)
            let fittedScale = naturalHeight > 0
                ? min(1, availableHeight / naturalHeight)
                : 1

            content
                .frame(width: proxy.size.width)
                .fixedSize(horizontal: false, vertical: true)
                .background {
                    GeometryReader { contentProxy in
                        Color.clear.preference(
                            key: OnboardingNaturalHeightPreferenceKey.self,
                            value: contentProxy.size.height
                        )
                    }
                }
                .scaleEffect(fittedScale, anchor: .top)
                .frame(
                    width: proxy.size.width,
                    height: proxy.size.height,
                    alignment: .top
                )
                .clipped()
        }
        .onPreferenceChange(OnboardingNaturalHeightPreferenceKey.self) { height in
            guard height.isFinite, height > 0 else { return }
            naturalHeight = height
        }
    }
}

private struct OnboardingNaturalHeightPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// Frosted "light blur" placeholder shown on the Home and Stats screens before any
/// sleep has been tracked, so new users see an intentional empty state rather than
/// fake data or blank cards.
struct NotEnoughDataView: View {
    var title: String = "Not enough sleep data"
    var message: String = "Track a night with Koala and your sleep stats will appear here."

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "moon.zzz.fill")
                .font(KoalaTypography.system(size: 40, weight: .bold))
                .foregroundStyle(KoalaTheme.lavender)
            Text(title)
                .font(KoalaTypography.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text(message)
                .font(KoalaTypography.system(size: 15, weight: .semibold))
                .foregroundStyle(KoalaTheme.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 320)
        .padding(.vertical, 44)
        .padding(.horizontal, 28)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(.white.opacity(0.12), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title). \(message)")
    }
}

/// White rounded card used across the redesigned Home and Statistics screens.
struct HomeCard<Content: View>: View {
    var padding: CGFloat = 24
    var cornerRadius: CGFloat = 32
    var showsShadow = true
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(KoalaTheme.cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .shadow(
                color: showsShadow ? Color.black.opacity(0.18) : .clear,
                radius: showsShadow ? 18 : 0,
                y: showsShadow ? 10 : 0
            )
    }
}

/// The folding, pinned-header card used by Home and other vertically scrolling
/// feeds. The caller supplies the scroll viewport's top edge in global space so
/// the body fold stays attached to the pinned header during drag and deceleration.
struct KoalaFoldingCard<Content: View>: View {
    let title: String
    let trailing: String?
    let clipTopY: CGFloat
    let maxWidth: CGFloat?
    @ViewBuilder private let content: () -> Content

    init(
        title: String,
        trailing: String? = nil,
        clipTopY: CGFloat,
        maxWidth: CGFloat? = KoalaFoldingCardLayout.columnMaxWidth,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.trailing = trailing
        self.clipTopY = clipTopY
        self.maxWidth = maxWidth
        self.content = content
    }

    var body: some View {
        Section {
            foldingBody
                .padding(.bottom, KoalaFoldingCardLayout.interCardSpacing)
        } header: {
            foldingHeader
        }
    }

    private var foldingHeader: some View {
        let viewportTop = clipTopY

        return HStack(spacing: 12) {
            Text(title)
                .font(KoalaTypography.textStyle(.sectionTitle))
                .foregroundStyle(KoalaTheme.ink)

            Spacer(minLength: 8)

            if let trailing {
                Text(trailing)
                    .font(KoalaTypography.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, KoalaFoldingCardLayout.horizontalContentPadding)
        .frame(maxWidth: .infinity, minHeight: KoalaFoldingCardLayout.foldedHeaderHeight)
        .background(
            KoalaTheme.cardSurface,
            in: RoundedRectangle(
                cornerRadius: KoalaFoldingCardLayout.cardCornerRadius,
                style: .continuous
            )
        )
        .padding(.horizontal, KoalaFoldingCardLayout.horizontalScreenPadding)
        .frame(maxWidth: maxWidth)
        .frame(maxWidth: .infinity)
        .compositingGroup()
        .visualEffect { content, proxy in
            let exitProgress = min(
                1,
                max(
                    0,
                    (
                        viewportTop
                            - proxy.frame(in: .global).minY
                            - KoalaFoldingCardLayout.headerExitStartOffset
                    )
                        / (
                            KoalaFoldingCardLayout.headerExitDistance
                                - KoalaFoldingCardLayout.headerExitStartOffset
                        )
                )
            )
            let easedExitProgress = exitProgress
                * exitProgress
                * (3 - (2 * exitProgress))

            return content
                .blur(
                    radius: KoalaFoldingCardLayout.headerExitBlurRadius
                        * easedExitProgress
                )
                .opacity(1 - easedExitProgress)
        }
        .zIndex(2)
        .accessibilityAddTraits(.isHeader)
    }

    private var foldingBody: some View {
        let bodyShape = UnevenRoundedRectangle(
            topLeadingRadius: 0,
            bottomLeadingRadius: KoalaFoldingCardLayout.cardCornerRadius,
            bottomTrailingRadius: KoalaFoldingCardLayout.cardCornerRadius,
            topTrailingRadius: 0,
            style: .continuous
        )

        return VStack(spacing: 0) {
            Rectangle()
                .fill(KoalaTheme.cardTrack)
                .frame(height: KoalaFoldingCardLayout.dividerHeight)
                .padding(.horizontal, KoalaFoldingCardLayout.horizontalContentPadding)
                .padding(.top, KoalaFoldingCardLayout.headerBodyOverlap)

            content()
                .padding(.horizontal, KoalaFoldingCardLayout.horizontalContentPadding)
                .padding(.top, KoalaFoldingCardLayout.contentTopSpacing)
                .padding(.bottom, KoalaFoldingCardLayout.contentBottomSpacing)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(KoalaTheme.cardSurface)
        .clipShape(bodyShape)
        .padding(.horizontal, KoalaFoldingCardLayout.horizontalScreenPadding)
        .frame(maxWidth: maxWidth)
        .frame(maxWidth: .infinity)
        .mask {
            GeometryReader { proxy in
                let foldedTop = max(
                    0,
                    clipTopY
                        + KoalaFoldingCardLayout.headerBodyOverlap
                        - proxy.frame(in: .global).minY
                )

                KoalaFoldingCardBodyMask(
                    foldedTop: foldedTop,
                    cornerRadius: KoalaFoldingCardLayout.cardCornerRadius
                )
            }
        }
        .padding(.top, -KoalaFoldingCardLayout.headerBodyOverlap)
    }
}

enum KoalaFoldingCardLayout {
    static let columnMaxWidth: CGFloat = 408
    static let cardCornerRadius: CGFloat = 28
    static let horizontalScreenPadding: CGFloat = 12
    static let horizontalContentPadding: CGFloat = 18
    static let foldedHeaderHeight: CGFloat = 60
    // Cover the complete continuous corner arc so the header/body join cannot
    // expose a tiny side notch at device scale.
    static let headerBodyOverlap: CGFloat = cardCornerRadius
    static let headerExitDistance: CGFloat = foldedHeaderHeight
    // Keep the header opaque while the attached body clears its underlap;
    // otherwise that opaque body edge reads as a second, slower fade.
    static let headerExitStartOffset: CGFloat = cardCornerRadius - 4
    static let headerExitBlurRadius: CGFloat = 10
    static let dividerHeight: CGFloat = 1
    static let contentTopSpacing: CGFloat = 12
    static let contentBottomSpacing: CGFloat = 18
    static let interCardSpacing: CGFloat = 8
}

private struct KoalaFoldingCardBodyMask: Shape {
    var foldedTop: CGFloat
    let cornerRadius: CGFloat

    var animatableData: CGFloat {
        get { foldedTop }
        set { foldedTop = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let visibleTop = min(max(rect.minY, foldedTop), rect.maxY)
        let visibleRect = CGRect(
            x: rect.minX,
            y: visibleTop,
            width: rect.width,
            height: max(0, rect.maxY - visibleTop)
        )
        let foldProgress = min(1, max(0, foldedTop / cornerRadius))
        let visibleCornerRadius = min(
            cornerRadius * foldProgress,
            visibleRect.height / 2
        )

        return UnevenRoundedRectangle(
            topLeadingRadius: visibleCornerRadius,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: visibleCornerRadius,
            style: .continuous
        )
        .path(in: visibleRect)
    }
}

struct KoalaHeader: View {
    let eyebrow: String
    let title: String
    let subtitle: String
    var symbol: String = "moon.stars.fill"

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(KoalaTheme.sleepGradient)
                Image(systemName: symbol)
                    .font(KoalaTypography.style(.title3, weight: .semibold))
                    .foregroundStyle(.black.opacity(0.72))
            }
            .frame(width: 52, height: 52)

            VStack(alignment: .leading, spacing: 5) {
                Text(eyebrow.uppercased())
                    .font(KoalaTypography.style(.caption, weight: .semibold))
                    .foregroundStyle(KoalaTheme.teal)
                Text(title)
                    .font(KoalaTypography.style(.largeTitle, weight: .bold))
                    .foregroundStyle(KoalaTheme.primaryText)
                Text(subtitle)
                    .font(KoalaTypography.style(.callout))
                    .foregroundStyle(KoalaTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

struct StatTile: View {
    let title: String
    let value: String
    let detail: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: symbol)
                    .font(KoalaTypography.style(.headline))
                    .foregroundStyle(tint)
                Spacer()
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(value)
                    .font(KoalaTypography.style(.title2, weight: .bold))
                    .foregroundStyle(KoalaTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(title)
                    .font(KoalaTypography.style(.subheadline, weight: .semibold))
                    .foregroundStyle(KoalaTheme.secondaryText)
                Text(detail)
                    .font(KoalaTypography.style(.caption))
                    .foregroundStyle(KoalaTheme.mutedText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 136, alignment: .leading)
        .koalaPanel(radius: 18)
    }
}

struct FactorChip: View {
    let factor: SleepFactor
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: factor.symbol)
            Text(factor.label)
                .lineLimit(1)
        }
        .font(KoalaTypography.style(.caption, weight: .semibold))
        .foregroundStyle(isSelected ? Color.black.opacity(0.8) : KoalaTheme.secondaryText)
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(isSelected ? factor.tint : KoalaTheme.surface)
        .clipShape(Capsule())
        .overlay {
            Capsule()
                .stroke(isSelected ? .clear : KoalaTheme.border, lineWidth: 1)
        }
    }
}

struct SectionTitle: View {
    let title: String
    let action: String?

    init(_ title: String, action: String? = nil) {
        self.title = title
        self.action = action
    }

    var body: some View {
        HStack {
            Text(title)
                .font(KoalaTypography.style(.headline, weight: .semibold))
                .foregroundStyle(KoalaTheme.primaryText)
            Spacer()
            if let action {
                Text(action)
                    .font(KoalaTypography.style(.caption, weight: .semibold))
                    .foregroundStyle(KoalaTheme.teal)
            }
        }
    }
}

/// Pill "Done"/CTA button used in the redesigned editor sheets (glass + iris tint).
struct KoalaSheetDoneButton: View {
    var title: String = "Done"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(KoalaTypography.system(size: 16, weight: .heavy))
                .foregroundStyle(.white)
                .padding(.horizontal, 22)
                .padding(.vertical, 10)
                .koalaGlass(in: Capsule(), tint: KoalaTheme.iris, interactive: true)
        }
        .buttonStyle(.plain)
    }
}

/// Stepper row styled for white cards: title/subtitle on the left, −/value/+ on the
/// right with circular iris buttons. Replaces the system `Stepper` in koala sheets.
struct KoalaStepperRow: View {
    let title: String
    var subtitle: String? = nil
    let value: String
    var canDecrement: Bool = true
    var canIncrement: Bool = true
    let onDecrement: () -> Void
    let onIncrement: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(KoalaTypography.system(size: 17, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(KoalaTypography.system(size: 13, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 12) {
                stepButton("minus", enabled: canDecrement, action: onDecrement)
                Text(value)
                    .font(KoalaTypography.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                    .frame(minWidth: 66)
                    .multilineTextAlignment(.center)
                stepButton("plus", enabled: canIncrement, action: onIncrement)
            }
        }
        .padding(.vertical, 6)
    }

    private func stepButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.impact(.light)
            action()
        } label: {
            Image(systemName: symbol)
                .font(KoalaTypography.system(size: 16, weight: .heavy))
                .foregroundStyle(enabled ? KoalaTheme.iris : KoalaTheme.inkMuted.opacity(0.4))
                .frame(width: 38, height: 38)
                .background((enabled ? KoalaTheme.iris : KoalaTheme.inkMuted).opacity(0.14), in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
