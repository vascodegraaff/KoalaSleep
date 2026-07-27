import SwiftUI

struct SleepSessionOutcomeNotice: View {
    let outcome: SleepSessionOutcome
    var actionTitle: String?
    var onAction: (() -> Void)?

    init(
        outcome: SleepSessionOutcome,
        actionTitle: String? = nil,
        onAction: (() -> Void)? = nil
    ) {
        self.outcome = outcome
        self.actionTitle = actionTitle
        self.onAction = onAction
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: outcome.systemImage)
                .font(KoalaTypography.system(size: 19, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 42, height: 42)
                .background(tint.opacity(0.14), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(outcome.title)
                        .font(KoalaTypography.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                    Text(outcome.message)
                        .font(KoalaTypography.system(size: 14, weight: .medium))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(outcome.title). \(outcome.message)")

                if let actionTitle, let onAction {
                    Button(actionTitle, action: onAction)
                        .font(KoalaTypography.system(size: 14, weight: .bold))
                        .foregroundStyle(tint)
                        .buttonStyle(.plain)
                        .padding(.top, 3)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(KoalaTheme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(tint.opacity(0.16), lineWidth: 1)
        }
    }

    private var tint: Color {
        switch outcome {
        case .usableRecording:
            KoalaTheme.goodGreen
        case .windowEstimateOnly:
            KoalaTheme.sky
        case .poorSignal, .microphoneDenied:
            KoalaTheme.amber
        case .incompleteData:
            KoalaTheme.coral
        case .manuallyEnded:
            KoalaTheme.lavender
        }
    }
}

#Preview("Sleep session outcomes") {
    ScrollView {
        VStack(spacing: 14) {
            ForEach(SleepSessionOutcome.allCases) { outcome in
                SleepSessionOutcomeNotice(
                    outcome: outcome,
                    actionTitle: outcome == .microphoneDenied ? "Open Settings" : nil,
                    onAction: outcome == .microphoneDenied ? {} : nil
                )
            }
        }
        .padding()
    }
    .background(KoalaTheme.night)
}
