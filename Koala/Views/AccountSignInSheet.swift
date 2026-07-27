import AuthenticationServices
import SwiftUI
import UIKit

struct AccountSignInSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var accountSession: AccountSessionController

    let authenticationMode: AccountAuthenticationMode
    let onAuthenticated: () -> Void

    init(
        authenticationMode: AccountAuthenticationMode = .createIfNeeded,
        onAuthenticated: @escaping () -> Void = {}
    ) {
        self.authenticationMode = authenticationMode
        self.onAuthenticated = onAuthenticated
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                VStack(spacing: 8) {
                    Text(title)
                        .font(KoalaTypography.style(.largeTitle, weight: .black))
                        .foregroundStyle(KoalaTheme.ink)

                    Text(subtitle)
                        .font(KoalaTypography.style(.subheadline, weight: .medium))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .multilineTextAlignment(.center)
                }

                KoalaAccountProviderButtons(
                    authenticationMode: authenticationMode,
                    onAuthenticationSucceeded: handleAuthenticationSucceeded,
                    onUITestProviderSelection: uiTestProviderSelection
                )

                if accountSession.isWorking {
                    ProgressView("Signing in…")
                        .font(KoalaTypography.style(.footnote, weight: .semibold))
                }

                if let errorMessage = accountSession.errorMessage {
                    Text(errorMessage)
                        .font(KoalaTypography.style(.footnote, weight: .semibold))
                        .foregroundStyle(KoalaTheme.amber)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(footer)
                    .font(KoalaTypography.style(.caption, weight: .medium))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color(hex: 0xF7F5F1))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") {
                        dismiss()
                    }
                }
            }
            .onAppear {
                accountSession.clearError()
            }
        }
    }

    private var title: String {
        switch authenticationMode {
        case .existingAccount: "Welcome back"
        case .createIfNeeded: "Your Koala account"
        }
    }

    private var subtitle: String {
        switch authenticationMode {
        case .existingAccount:
            "Use the Apple or Google account you previously used with Koala."
        case .createIfNeeded:
            "Create an account or sign in with a secure identity provider."
        }
    }

    private var footer: String {
        switch authenticationMode {
        case .existingAccount:
            "New to Koala? Close this and tap Get Started. Your account is created after onboarding."
        case .createIfNeeded:
            "Koala stores provider identity details and account sessions, never your Apple or Google password."
        }
    }

    private var uiTestProviderSelection: ((AccountProvider) -> Void)? {
        guard let result = AppConfiguration.accountAuthenticationUITestResult else {
            return nil
        }
        return { _ in
            accountSession.clearError()
            switch result {
            case .existingAccount:
                handleAuthenticationSucceeded()
            case .accountNotFound:
                accountSession.errorMessage =
                    "No Koala account found. Complete onboarding to create one."
            }
        }
    }

    private func handleAuthenticationSucceeded() {
        dismiss()
        onAuthenticated()
    }
}

struct KoalaAccountProviderButtons: View {
    @EnvironmentObject private var accountSession: AccountSessionController

    let authenticationMode: AccountAuthenticationMode
    let onAuthenticationSucceeded: () -> Void
    let onUITestProviderSelection: ((AccountProvider) -> Void)?

    init(
        authenticationMode: AccountAuthenticationMode = .createIfNeeded,
        onAuthenticationSucceeded: @escaping () -> Void = {},
        onUITestProviderSelection: ((AccountProvider) -> Void)? = nil
    ) {
        self.authenticationMode = authenticationMode
        self.onAuthenticationSucceeded = onAuthenticationSucceeded
        self.onUITestProviderSelection = onUITestProviderSelection
    }

    var body: some View {
        VStack(spacing: 12) {
            if AppConfiguration.isUITest, let onUITestProviderSelection {
                Button {
                    onUITestProviderSelection(.apple)
                } label: {
                    KoalaProviderButtonLabel(provider: .apple)
                }
                .buttonStyle(KoalaProviderPressStyle())
                .disabled(accountSession.isWorking)
                .accessibilityIdentifier("account.signin.apple")
            } else {
                SignInWithAppleButton(.continue) { request in
                    // Existing-account lookup only needs Apple's stable subject.
                    // Keep contact scopes for the account-creation step at the end
                    // of onboarding, where Koala can actually use them.
                    request.requestedScopes = authenticationMode == .existingAccount
                        ? []
                        : [.fullName, .email]
                    accountSession.clearError()
                } onCompletion: { result in
                    switch result {
                    case .success(let authorization):
                        guard let credential = authorization.credential
                            as? ASAuthorizationAppleIDCredential else {
                            return
                        }
                        Task {
                            let didAuthenticate = await accountSession.signInWithApple(
                                credential: credential,
                                mode: authenticationMode
                            )
                            if didAuthenticate {
                                onAuthenticationSucceeded()
                            }
                        }
                    case .failure(let error):
                        if (error as? ASAuthorizationError)?.code != .canceled {
                            accountSession.errorMessage =
                                "Apple Sign-In could not be completed. Please try again."
                        }
                    }
                }
                .signInWithAppleButtonStyle(.black)
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .disabled(accountSession.isWorking)
                .accessibilityIdentifier("account.signin.apple")
            }

            Button {
                if AppConfiguration.isUITest, let onUITestProviderSelection {
                    onUITestProviderSelection(.google)
                } else {
                    accountSession.clearError()
                    Task {
                        let didAuthenticate = await accountSession.signInWithGoogle(
                            mode: authenticationMode
                        )
                        if didAuthenticate {
                            onAuthenticationSucceeded()
                        }
                    }
                }
            } label: {
                KoalaProviderButtonLabel(provider: .google)
            }
            .buttonStyle(KoalaProviderPressStyle())
            .disabled(accountSession.isWorking)
            .accessibilityIdentifier("account.signin.google")
        }
        .opacity(accountSession.isWorking ? 0.58 : 1)
    }
}

private struct KoalaProviderButtonLabel: View {
    let provider: AccountProvider

    var body: some View {
        HStack(spacing: 12) {
            providerMark

            Text(provider == .apple ? "Continue with Apple" : "Continue with Google")
                .font(KoalaTypography.style(.title3, weight: .medium))
        }
        .foregroundStyle(provider == .apple ? Color.white : Color(hex: 0x1F1F1F))
        .frame(maxWidth: .infinity)
        .frame(height: 58)
        .background(
            provider == .apple ? Color.black : Color.white,
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .overlay {
            if provider == .google {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.black.opacity(0.10), lineWidth: 1)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder
    private var providerMark: some View {
        switch provider {
        case .apple:
            Image(systemName: "apple.logo")
                .font(KoalaTypography.style(.title3, weight: .semibold))
                .frame(width: 22, height: 22)
                .accessibilityHidden(true)
        case .google:
            GoogleBrandMark()
        }
    }
}

private struct GoogleBrandMark: View {
    var body: some View {
        if let image = googleImage {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 20, height: 20)
                .accessibilityHidden(true)
        } else {
            Text("G")
                .font(KoalaTypography.style(.headline, weight: .bold))
                .foregroundStyle(Color(hex: 0x4285F4))
                .frame(width: 20, height: 20)
                .accessibilityHidden(true)
        }
    }

    private var googleImage: UIImage? {
        guard let bundleURL = Bundle.main.url(
            forResource: "GoogleSignIn_GoogleSignIn",
            withExtension: "bundle"
        ),
        let bundle = Bundle(url: bundleURL)
        else {
            return nil
        }

        return UIImage(named: "google", in: bundle, compatibleWith: nil)
    }
}

private struct KoalaProviderPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.985 : 1))
            .brightness(configuration.isPressed ? -0.025 : 0)
            .animation(
                reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.8),
                value: configuration.isPressed
            )
    }
}

struct AccountManagementSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var accountSession: AccountSessionController
    @State private var isConfirmingDeletion = false

    var body: some View {
        NavigationStack {
            Form {
                if let user = accountSession.user {
                    Section("Account") {
                        LabeledContent("Account ID", value: user.id.uuidString)
                        if let email = user.email {
                            LabeledContent("Email", value: email)
                        }
                        LabeledContent(
                            "Created",
                            value: user.createdAt.formatted(date: .abbreviated, time: .omitted)
                        )
                    }

                    Section {
                        Button("Sign Out") {
                            Task {
                                await accountSession.signOut()
                                dismiss()
                            }
                        }
                        Button("Delete Account", role: .destructive) {
                            isConfirmingDeletion = true
                        }
                    } footer: {
                        Text("Deleting removes the active account and its sessions. Database backups expire under Koala’s backup-retention policy.")
                    }
                }

                if let errorMessage = accountSession.errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Koala Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .alert(
                "Delete your Koala account?",
                isPresented: $isConfirmingDeletion
            ) {
                Button("Cancel", role: .cancel) {}
                Button("Delete Account", role: .destructive) {
                    Task {
                        await accountSession.deleteAccount()
                        if !accountSession.isSignedIn {
                            dismiss()
                        }
                    }
                }
            } message: {
                Text("This permanently deletes the active account record and signs out every saved session.")
            }
        }
    }
}
