import Foundation
import SwiftUI

/// Publication-ready evidence for the onboarding social-proof screen.
///
/// There is intentionally no public memberwise initializer and no sample fixture.
/// Callers must choose a provenance-specific factory and provide the reference for
/// the underlying evidence. The reference is not shown to users, but should resolve
/// to a retained review snapshot, testimonial release, or approved outcome report.
struct VerifiedSocialProofContent: Equatable, Sendable {
    enum Proof: Equatable, Sendable {
        case testimonial(
            quote: String,
            attribution: String,
            context: String?
        )
        case appStoreRating(
            value: Double,
            reviewCount: Int,
            storefront: String
        )
        case measuredOutcome(
            statement: String,
            cohort: String
        )
    }

    enum Provenance: Equatable, Sendable {
        case permissionedTestimonial(
            releaseReference: String,
            approvedAt: Date
        )
        case appStoreSnapshot(
            snapshotReference: String,
            capturedAt: Date
        )
        case approvedOutcomeReport(
            reportReference: String,
            approvedAt: Date
        )
    }

    let eyebrow: String
    let title: String
    let proof: Proof
    let provenance: Provenance

    private init(
        eyebrow: String,
        title: String,
        proof: Proof,
        provenance: Provenance
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.proof = proof
        self.provenance = provenance
    }

    static func permissionedTestimonial(
        eyebrow: String,
        title: String,
        quote: String,
        attribution: String,
        context: String? = nil,
        releaseReference: String,
        approvedAt: Date
    ) -> Self? {
        guard
            hasText(eyebrow),
            hasText(title),
            hasText(quote),
            hasText(attribution),
            hasText(releaseReference),
            context.map { hasText($0) } ?? true
        else {
            return nil
        }

        return Self(
            eyebrow: eyebrow,
            title: title,
            proof: .testimonial(
                quote: quote,
                attribution: attribution,
                context: context
            ),
            provenance: .permissionedTestimonial(
                releaseReference: releaseReference,
                approvedAt: approvedAt
            )
        )
    }

    static func appStoreRating(
        eyebrow: String,
        title: String,
        value: Double,
        reviewCount: Int,
        storefront: String,
        snapshotReference: String,
        capturedAt: Date
    ) -> Self? {
        guard
            hasText(eyebrow),
            hasText(title),
            (1 ... 5).contains(value),
            reviewCount > 0,
            hasText(storefront),
            hasText(snapshotReference)
        else {
            return nil
        }

        return Self(
            eyebrow: eyebrow,
            title: title,
            proof: .appStoreRating(
                value: value,
                reviewCount: reviewCount,
                storefront: storefront
            ),
            provenance: .appStoreSnapshot(
                snapshotReference: snapshotReference,
                capturedAt: capturedAt
            )
        )
    }

    static func measuredOutcome(
        eyebrow: String,
        title: String,
        statement: String,
        cohort: String,
        reportReference: String,
        approvedAt: Date
    ) -> Self? {
        guard
            hasText(eyebrow),
            hasText(title),
            hasText(statement),
            hasText(cohort),
            hasText(reportReference)
        else {
            return nil
        }

        return Self(
            eyebrow: eyebrow,
            title: title,
            proof: .measuredOutcome(
                statement: statement,
                cohort: cohort
            ),
            provenance: .approvedOutcomeReport(
                reportReference: reportReference,
                approvedAt: approvedAt
            )
        )
    }

    private static func hasText(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var sourceDisclosure: String {
        switch (proof, provenance) {
        case let (
            .testimonial,
            .permissionedTestimonial(_, approvedAt)
        ):
            "Shared with permission · approved \(Self.shortDate(approvedAt))"
        case let (
            .appStoreRating(_, _, storefront),
            .appStoreSnapshot(_, capturedAt)
        ):
            "Apple App Store · \(storefront) · captured \(Self.shortDate(capturedAt))"
        case let (
            .measuredOutcome(_, cohort),
            .approvedOutcomeReport(_, approvedAt)
        ):
            "\(cohort) · report approved \(Self.shortDate(approvedAt))"
        default:
            // Factories prevent mismatched proof and provenance. Keeping the
            // fallback neutral avoids overstating verification if data is ever
            // decoded or migrated through a future path.
            "Source documentation on file"
        }
    }

    var accessibilityProof: String {
        switch proof {
        case let .testimonial(quote, attribution, context):
            [quote, attribution, context]
                .compactMap { $0 }
                .joined(separator: ". ")
        case let .appStoreRating(value, reviewCount, storefront):
            "\(Self.ratingText(value)) out of 5 stars from \(reviewCount.formatted()) ratings in the \(storefront) App Store."
        case let .measuredOutcome(statement, cohort):
            "\(statement). \(cohort)."
        }
    }

    fileprivate var symbolName: String {
        switch proof {
        case .testimonial:
            "quote.opening"
        case .appStoreRating:
            "star.fill"
        case .measuredOutcome:
            "chart.line.uptrend.xyaxis"
        }
    }

    fileprivate static func ratingText(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)))
    }

    private static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day().year())
    }
}

/// Claim-safe social-proof content for insertion inside the existing onboarding
/// scroll and CTA chrome. This view deliberately owns neither navigation nor a
/// Continue button.
struct VerifiedSocialProofView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title) private var graphicSize: CGFloat = 156

    let content: VerifiedSocialProofContent

    @State private var isAnimating = false

    var body: some View {
        VStack(spacing: 24) {
            header
            proofGraphic
            proofCard
        }
        .frame(maxWidth: .infinity)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) {
                isAnimating = true
            }
        }
        .onChange(of: reduceMotion) { _, shouldReduceMotion in
            if shouldReduceMotion {
                isAnimating = false
            }
        }
    }

    private var header: some View {
        VStack(spacing: 9) {
            Text(content.eyebrow.uppercased())
                .font(KoalaTypography.style(.caption, weight: .heavy))
                .tracking(1.4)
                .foregroundStyle(KoalaTheme.iris)

            Text(content.title)
                .font(KoalaTypography.style(.largeTitle, weight: .bold))
                .tracking(-0.5)
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var proofGraphic: some View {
        ZStack {
            Circle()
                .fill(KoalaTheme.iris.opacity(0.09))
                .frame(width: graphicSize, height: graphicSize)
                .scaleEffect(isAnimating ? 1.06 : 0.96)

            Circle()
                .stroke(KoalaTheme.iris.opacity(0.2), lineWidth: 2)
                .frame(width: graphicSize * 0.77, height: graphicSize * 0.77)

            Image(systemName: content.symbolName)
                .font(KoalaTypography.system(size: graphicSize * 0.32, weight: .bold))
                .foregroundStyle(KoalaTheme.iris)

            ForEach(0 ..< 3, id: \.self) { index in
                Circle()
                    .fill(index == 1 ? KoalaTheme.teal : KoalaTheme.amber)
                    .frame(width: graphicSize * 0.075, height: graphicSize * 0.075)
                    .offset(y: -(graphicSize * 0.57))
                    .rotationEffect(.degrees(Double(index) * 120 + (isAnimating ? 7 : 0)))
            }
        }
        .frame(minHeight: graphicSize * 1.15)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var proofCard: some View {
        VStack(spacing: 16) {
            switch content.proof {
            case let .testimonial(quote, attribution, context):
                testimonial(quote: quote, attribution: attribution, context: context)
            case let .appStoreRating(value, reviewCount, storefront):
                rating(value: value, reviewCount: reviewCount, storefront: storefront)
            case let .measuredOutcome(statement, cohort):
                outcome(statement: statement, cohort: cohort)
            }

            Divider()

            Label(content.sourceDisclosure, systemImage: "checkmark.seal.fill")
                .font(KoalaTypography.style(.caption, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(22)
        .background(.white.opacity(0.86))
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(.white.opacity(0.9), lineWidth: 1)
        }
        .shadow(color: KoalaTheme.iris.opacity(0.12), radius: 24, y: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(content.accessibilityProof) \(content.sourceDisclosure)")
    }

    private func testimonial(
        quote: String,
        attribution: String,
        context: String?
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("“\(quote)”")
                .font(KoalaTypography.style(.title2, weight: .bold))
                .foregroundStyle(KoalaTheme.ink)
                .fixedSize(horizontal: false, vertical: true)

            Text(attribution)
                .font(KoalaTypography.style(.subheadline, weight: .bold))
                .foregroundStyle(KoalaTheme.iris)

            if let context {
                Text(context)
                    .font(KoalaTypography.style(.subheadline))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rating(
        value: Double,
        reviewCount: Int,
        storefront: String
    ) -> some View {
        VStack(spacing: 10) {
            Text(VerifiedSocialProofContent.ratingText(value))
                .font(KoalaTypography.system(.largeTitle, design: .rounded, weight: .heavy))
                .foregroundStyle(KoalaTheme.ink)

            HStack(spacing: 7) {
                ForEach(0 ..< 5, id: \.self) { _ in
                    Image(systemName: "star.fill")
                        .foregroundStyle(KoalaTheme.amber)
                }
            }
            .font(KoalaTypography.style(.title3))

            Text("\(reviewCount.formatted()) ratings · \(storefront) App Store")
                .font(KoalaTypography.style(.subheadline, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private func outcome(statement: String, cohort: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(statement)
                .font(KoalaTypography.style(.title2, weight: .bold))
                .foregroundStyle(KoalaTheme.ink)
                .fixedSize(horizontal: false, vertical: true)

            Label(cohort, systemImage: "person.3.fill")
                .font(KoalaTypography.style(.subheadline, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
