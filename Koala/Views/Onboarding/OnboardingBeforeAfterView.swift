import SwiftUI

struct OnboardingBeforeAfterView: View {
    let onContinue: () -> Void

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Image("OnboardingBeforeAfter")
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                    .blur(radius: 28)
                    .scaleEffect(1.16)
                    .zIndex(0)
                    .accessibilityHidden(true)

                Image("OnboardingBeforeAfter")
                    .resizable()
                    .scaledToFit()
                    .frame(width: proxy.size.width * 1.06)
                    .mask {
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0),
                                .init(color: .black, location: 0.18),
                                .init(color: .black, location: 0.84),
                                .init(color: .clear, location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                    .position(
                        x: proxy.size.width / 2,
                        y: proxy.size.height * 0.50
                    )
                    .zIndex(1)
                    .accessibilityLabel(
                        "A tired koala at night beside a happy koala in the morning"
                    )

                edgeContrast
                    .allowsHitTesting(false)
                    .zIndex(2)

                VStack(spacing: 11) {
                    waykStyleRating

                    Text("Stop hitting snooze\nBecome a morning person")
                        .font(KoalaTypography.textStyle(.displayTitle))
                        .tracking(-0.65)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.78)
                        .lineSpacing(-1)
                        .shadow(color: Color.black.opacity(0.34), radius: 12, y: 3)
                        .accessibilityAddTraits(.isHeader)
                }
                .padding(.horizontal, 24)
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, max(68, proxy.safeAreaInsets.top + 34))
                .zIndex(3)

                Button(action: onContinue) {
                    HStack(spacing: 10) {
                        Text("Continue")
                        Spacer()
                        Image(systemName: "arrow.right")
                            .font(KoalaTypography.symbol(size: 17, weight: .bold))
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(0.13), in: Circle())
                    }
                    .font(KoalaTypography.textStyle(.control))
                    .foregroundStyle(.white)
                    .padding(.leading, 22)
                    .padding(.trailing, 10)
                    .padding(.vertical, 10)
                    .background(
                        Color(hex: 0x191A20),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                    )
                    .shadow(color: Color.black.opacity(0.20), radius: 18, y: 10)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("onboarding.primary-action")
                .padding(.horizontal, 22)
                .padding(.bottom, max(28, proxy.safeAreaInsets.bottom + 28))
                .frame(maxHeight: .infinity, alignment: .bottom)
                .zIndex(3)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
        .statusBarHidden()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding.before-after")
    }

    private var edgeContrast: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [
                    Color.black.opacity(0.46),
                    Color(hex: 0x10182E).opacity(0.18),
                    .clear
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 300)

            Spacer()

            LinearGradient(
                colors: [
                    .clear,
                    Color.black.opacity(0.28)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 210)
        }
    }

    private var waykStyleRating: some View {
        HStack(spacing: 9) {
            Image(systemName: "laurel.leading")

            HStack(spacing: 5) {
                ForEach(0..<5, id: \.self) { _ in
                    ZStack {
                        Image(systemName: "star.fill")
                            .foregroundStyle(Color(hex: 0xA06B16))
                            .offset(y: 2)

                        Image(systemName: "star.fill")
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [
                                        Color(hex: 0xFFF2A1),
                                        Color(hex: 0xE8B842),
                                        Color(hex: 0xB97A1B)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
                }
            }

            Image(systemName: "laurel.trailing")
        }
        .font(KoalaTypography.symbol(size: 20, weight: .bold))
        .foregroundStyle(.white.opacity(0.92))
        .shadow(color: Color.black.opacity(0.32), radius: 7, y: 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Five stars")
    }
}

#Preview {
    ZStack {
        OnboardingTheme.canvas
            .ignoresSafeArea()

        OnboardingBeforeAfterView {}
    }
    .preferredColorScheme(.light)
}
