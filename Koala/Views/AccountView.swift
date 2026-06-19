import SwiftUI

struct AccountView: View {
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @State private var paywallFeature: PremiumFeature?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    KoalaHeader(
                        eyebrow: "Account",
                        title: "Koala Premium",
                        subtitle: "Manage your subscription, restore purchases, and check RevenueCat setup.",
                        symbol: "person.crop.circle.fill"
                    )

                    statusPanel

                    if !subscriptions.hasPremium {
                        PremiumLockedPanel(feature: .all) {
                            paywallFeature = .all
                        }
                    }

                    actionsPanel
                    setupPanel
                }
                .padding(20)
                .padding(.bottom, 24)
            }
            .background(KoalaTheme.background.ignoresSafeArea())
            .navigationTitle("Account")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $paywallFeature) { feature in
                PaywallView(feature: feature)
            }
        }
    }

    private var statusPanel: some View {
        HStack(spacing: 14) {
            Image(systemName: subscriptions.hasPremium ? "crown.fill" : "lock.fill")
                .font(.title2)
                .foregroundStyle(subscriptions.hasPremium ? KoalaTheme.amber : KoalaTheme.mutedText)
                .frame(width: 48, height: 48)
                .background((subscriptions.hasPremium ? KoalaTheme.amber : KoalaTheme.surface).opacity(0.16))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 5) {
                Text(subscriptions.hasPremium ? "Premium active" : "Free plan")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(KoalaTheme.primaryText)
                Text(subscriptions.hasPremium ? "All premium gates are unlocked on this device." : "Basic sleep tracking is available. Premium unlocks deeper tools.")
                    .font(.callout)
                    .foregroundStyle(KoalaTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()
        }
        .padding(18)
        .koalaPanel()
    }

    private var actionsPanel: some View {
        VStack(spacing: 12) {
            Button {
                paywallFeature = .all
            } label: {
                Label(subscriptions.hasPremium ? "View Premium" : "Upgrade", systemImage: "sparkles")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(KoalaTheme.teal)

            Button {
                Task {
                    await subscriptions.restorePurchases()
                }
            } label: {
                Label("Restore purchases", systemImage: "arrow.clockwise")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .tint(KoalaTheme.lavender)

            #if DEBUG
            Button {
                if subscriptions.hasPremium {
                    subscriptions.disableDebugPremium()
                } else {
                    subscriptions.enableDebugPremium()
                }
            } label: {
                Label(subscriptions.hasPremium ? "Disable Debug Premium" : "Enable Debug Premium", systemImage: "hammer.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .tint(KoalaTheme.amber)
            #endif

            if let message = subscriptions.purchaseMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(KoalaTheme.amber)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .koalaPanel()
    }

    private var setupPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("RevenueCat setup")
            SetupRow(title: "SDK key", value: subscriptions.isConfigured ? "Configured" : "Missing")
            SetupRow(title: "Entitlement", value: "premium")
            SetupRow(title: "Offering", value: subscriptions.packages.isEmpty ? "No packages" : "\(subscriptions.packages.count) packages")
            Text("Replace `REVENUECAT_API_KEY` in Info.plist, create a `premium` entitlement in RevenueCat, then attach monthly and annual packages to the current offering.")
                .font(.caption)
                .foregroundStyle(KoalaTheme.mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .koalaPanel()
    }
}

private struct SetupRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(KoalaTheme.secondaryText)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(KoalaTheme.primaryText)
        }
    }
}
