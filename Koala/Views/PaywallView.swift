import RevenueCat
import SwiftUI

struct PaywallView: View {
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @Environment(\.dismiss) private var dismiss

    let feature: PremiumFeature
    @State private var selectedPackageID: String?

    private var selectedPackage: Package? {
        if let selectedPackageID {
            return subscriptions.packages.first { $0.identifier == selectedPackageID }
        }
        return subscriptions.recommendedPackage
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    hero
                    benefits
                    plans
                    primaryAction
                    footer
                }
                .padding(20)
                .padding(.bottom, 28)
            }
            .background(KoalaTheme.background.ignoresSafeArea())
            .navigationTitle("Upgrade")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.headline.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(KoalaTheme.secondaryText)
                    .accessibilityLabel("Close paywall")
                }
            }
            .task {
                await subscriptions.refresh()
                selectedPackageID = subscriptions.recommendedPackage?.identifier
            }
            .onChange(of: subscriptions.packages) { _, packages in
                guard selectedPackageID == nil else { return }
                selectedPackageID = packages.first?.identifier
            }
        }
    }

    private var hero: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(KoalaTheme.sleepGradient)
                Image(systemName: feature.symbol)
                    .font(.system(size: 36, weight: .bold))
                    .foregroundStyle(.black.opacity(0.75))
            }
            .frame(width: 92, height: 92)

            VStack(spacing: 8) {
                Text(feature.title)
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(KoalaTheme.primaryText)
                    .multilineTextAlignment(.center)
                Text(feature.subtitle)
                    .font(.callout)
                    .foregroundStyle(KoalaTheme.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(PremiumFeature.paywallBenefits, id: \.self) { benefit in
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.headline)
                        .foregroundStyle(KoalaTheme.moss)
                    Text(benefit)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(KoalaTheme.primaryText)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(18)
        .koalaPanel()
    }

    @ViewBuilder
    private var plans: some View {
        if subscriptions.packages.isEmpty {
            VStack(spacing: 10) {
                PlanPlaceholderRow(title: "Annual", price: "$39.99 / year", detail: "Best value once products are configured.")
                PlanPlaceholderRow(title: "Monthly", price: "$5.99 / month", detail: "Flexible monthly access.")
            }
        } else {
            VStack(spacing: 10) {
                ForEach(subscriptions.packages, id: \.identifier) { package in
                    Button {
                        selectedPackageID = package.identifier
                    } label: {
                        PackagePlanRow(
                            package: package,
                            isSelected: package.identifier == selectedPackage?.identifier
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var primaryAction: some View {
        VStack(spacing: 12) {
            Button {
                guard let selectedPackage else { return }
                Task {
                    await subscriptions.purchase(selectedPackage)
                    if subscriptions.hasPremium {
                        dismiss()
                    }
                }
            } label: {
                HStack {
                    if subscriptions.isLoading {
                        ProgressView()
                            .tint(.black)
                    }
                    Text(primaryButtonTitle)
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(KoalaTheme.teal)
            .disabled(selectedPackage == nil || subscriptions.isLoading)

            Button {
                Task {
                    await subscriptions.restorePurchases()
                }
            } label: {
                Text("Restore purchases")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(KoalaTheme.teal)

            #if DEBUG
            Button {
                subscriptions.enableDebugPremium()
                dismiss()
            } label: {
                Label("Use Debug Premium", systemImage: "hammer.fill")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(KoalaTheme.amber)
            #endif
        }
    }

    private var footer: some View {
        VStack(spacing: 10) {
            if let message = subscriptions.purchaseMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(KoalaTheme.amber)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("Subscription renews automatically unless canceled at least 24 hours before renewal. Manage or cancel in App Store settings.")
                .font(.caption)
                .foregroundStyle(KoalaTheme.mutedText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var primaryButtonTitle: String {
        if subscriptions.packages.isEmpty {
            return "Products unavailable"
        }
        if let selectedPackage {
            return "Continue - \(selectedPackage.storeProduct.localizedPriceString)"
        }
        return "Continue"
    }
}

private struct PackagePlanRow: View {
    let package: Package
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title3.weight(.semibold))
                .foregroundStyle(isSelected ? KoalaTheme.moss : KoalaTheme.mutedText)

            VStack(alignment: .leading, spacing: 4) {
                Text(package.storeProduct.localizedTitle)
                    .font(.headline)
                    .foregroundStyle(KoalaTheme.primaryText)
                Text(package.storeProduct.localizedDescription)
                    .font(.caption)
                    .foregroundStyle(KoalaTheme.secondaryText)
                    .lineLimit(2)
            }

            Spacer()

            Text(package.storeProduct.localizedPriceString)
                .font(.headline.weight(.bold))
                .foregroundStyle(KoalaTheme.teal)
        }
        .padding(16)
        .koalaPanel(radius: 18)
    }
}

private struct PlanPlaceholderRow: View {
    let title: String
    let price: String
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "circle")
                .font(.title3.weight(.semibold))
                .foregroundStyle(KoalaTheme.mutedText)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(KoalaTheme.primaryText)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(KoalaTheme.secondaryText)
            }

            Spacer()

            Text(price)
                .font(.headline.weight(.bold))
                .foregroundStyle(KoalaTheme.teal)
        }
        .padding(16)
        .koalaPanel(radius: 18)
    }
}
