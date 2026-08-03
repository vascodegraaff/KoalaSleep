import SwiftUI

struct OnboardingResearchProofView: View {
    @State private var presentedSheet: PresentedSheet?

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "atom")
                    .font(KoalaTypography.symbol(size: 15, weight: .bold))
                    .foregroundStyle(OnboardingTheme.guide)

                Text("RESEARCH-BACKED")
                    .font(KoalaTypography.style(.subheadline, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(KoalaTheme.ink)
            }
            .padding(.horizontal, 17)
            .padding(.vertical, 10)
            .background(OnboardingTheme.surface, in: Capsule())
            .overlay {
                Capsule()
                    .stroke(OnboardingTheme.guide.opacity(0.65), lineWidth: 1.5)
            }
            .shadow(color: KoalaTheme.ink.opacity(0.06), radius: 8, y: 4)
            .accessibilityElement(children: .combine)

            Text("Koala Sleep is built on what top sleep research proves")
                .font(KoalaTypography.textStyle(.displayTitle))
                .tracking(-0.75)
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(4)
                .minimumScaleFactor(0.78)
                .lineSpacing(-2)
                .accessibilityAddTraits(.isHeader)

            Text("Your reset focuses on the sleep habits with the strongest evidence.")
                .font(KoalaTypography.textStyle(.body))
                .foregroundStyle(KoalaTheme.inkSub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            evidenceCard

            Button("View research sources") {
                presentedSheet = .sources
            }
            .font(KoalaTypography.textStyle(.supporting))
            .foregroundStyle(KoalaTheme.inkSub)
            .underline()
            .buttonStyle(.plain)
            .accessibilityHint("Opens the studies cited on this screen")
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding.research-proof")
        .sheet(item: $presentedSheet) { _ in
            ResearchSourcesSheet()
        }
    }

    private var evidenceCard: some View {
        VStack(spacing: 0) {
            ResearchEvidenceRow(
                imageName: "HarvardMedicalSchool",
                logoSize: CGSize(width: 118, height: 48),
                title: "6 hours can build sleep debt",
                detail: "Harvard + UPenn · 2003 controlled study"
            )

            Divider()

            ResearchEvidenceRow(
                imageName: "NationalSleepFoundation",
                logoSize: CGSize(width: 102, height: 58),
                title: "Consistent sleep and wake times",
                detail: "2023 expert consensus"
            )

            Divider()

            ResearchEvidenceRow(
                imageName: "SleepOxfordAcademic",
                logoSize: CGSize(width: 104, height: 58),
                title: "Regularity predicts long-term health",
                detail: "2023 cohort · 60,977 people"
            )
        }
        .padding(.horizontal, 14)
        .background(Color.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white, lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.07), radius: 18, y: 10)
    }

    private enum PresentedSheet: String, Identifiable {
        case sources

        var id: String { rawValue }
    }
}

private struct ResearchEvidenceRow: View {
    let imageName: String
    let logoSize: CGSize
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            Image(imageName)
                .resizable()
                .scaledToFit()
                .frame(width: logoSize.width, height: logoSize.height)
                .frame(width: 120, alignment: .leading)
                .accessibilityHidden(true)

            Rectangle()
                .fill(KoalaTheme.cardTrack)
                .frame(width: 1, height: 54)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(KoalaTypography.textStyle(.cardTitle))
                    .foregroundStyle(KoalaTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text(detail)
                    .font(KoalaTypography.textStyle(.caption))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title). \(detail)")
    }
}

private struct ResearchSourcesSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                sourceLink(
                    title: "Cumulative sleep restriction",
                    detail: "Harvard + UPenn · controlled study · 48 adults",
                    url: "https://pubmed.ncbi.nlm.nih.gov/12683469/"
                )
                sourceLink(
                    title: "The importance of sleep regularity",
                    detail: "National Sleep Foundation · expert consensus",
                    url: "https://pubmed.ncbi.nlm.nih.gov/37684151/"
                )
                sourceLink(
                    title: "Sleep regularity and mortality",
                    detail: "SLEEP · prospective cohort · 60,977 participants",
                    url: "https://academic.oup.com/sleep/article/47/1/zsad253/7280269"
                )

                Section {
                    Text("The cohort result is an association and does not prove that regular sleep timing causes a longer life.")
                        .font(KoalaTypography.textStyle(.supporting))
                        .foregroundStyle(KoalaTheme.inkSub)
                }
            }
            .navigationTitle("Research sources")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.light)
    }

    private func sourceLink(title: String, detail: String, url: String) -> some View {
        Link(destination: URL(string: url)!) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(KoalaTypography.textStyle(.bodyEmphasis))
                    .foregroundStyle(KoalaTheme.ink)
                Text(detail)
                    .font(KoalaTypography.textStyle(.supporting))
                    .foregroundStyle(KoalaTheme.inkSub)
            }
            .padding(.vertical, 4)
        }
    }
}

#Preview {
    ZStack {
        OnboardingTheme.canvas
            .ignoresSafeArea()

        OnboardingResearchProofView()
            .padding(22)
    }
    .preferredColorScheme(.light)
}
