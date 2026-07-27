import AuthenticationServices
import Foundation
import Security
import UIKit

#if canImport(GoogleSignIn)
@preconcurrency import GoogleSignIn
#endif

struct KoalaAccountUser: Codable, Equatable, Sendable {
    let id: UUID
    let email: String?
    let displayName: String?
    let createdAt: Date

    private enum CodingKeys: String, CodingKey {
        case id
        case email
        case displayName = "display_name"
        case createdAt = "created_at"
    }
}

@MainActor
final class AccountSessionController: ObservableObject {
    @Published private(set) var user: KoalaAccountUser?
    @Published private(set) var isWorking = false
    @Published var errorMessage: String?

    var isSignedIn: Bool { user != nil }

    private let configuration: AccountAPIConfiguration?
    private let session: URLSession
    private let tokenStore: RefreshTokenStore
    private let installationID: UUID
    private var accessToken: String?
    private var accessTokenExpiresAt: Date?
    private var hasAttemptedRestore = false

    init(
        configuration: AccountAPIConfiguration? = .fromMainBundle(),
        session: URLSession = .shared,
        tokenStore: RefreshTokenStore = KeychainRefreshTokenStore(),
        installationID: UUID = KoalaInstallationIdentifier.current()
    ) {
        self.configuration = configuration
        self.session = session
        self.tokenStore = tokenStore
        self.installationID = installationID
    }

    func restoreSession() async {
        guard !hasAttemptedRestore else { return }
        hasAttemptedRestore = true
        guard let refreshToken = tokenStore.load() else { return }

        isWorking = true
        defer { isWorking = false }
        do {
            try await refresh(using: refreshToken)
        } catch {
            clearLocalSession()
        }
    }

    @discardableResult
    func signInWithApple(
        credential: ASAuthorizationAppleIDCredential,
        mode: AccountAuthenticationMode = .createIfNeeded
    ) async -> Bool {
        guard let tokenData = credential.identityToken,
              let identityToken = String(data: tokenData, encoding: .utf8),
              !identityToken.isEmpty else {
            errorMessage = "Apple did not return a usable identity token. Please try again."
            return false
        }

        let displayName = credential.fullName.map {
            PersonNameComponentsFormatter().string(from: $0)
        }
        return await exchangeProviderToken(
            provider: .apple,
            identityToken: identityToken,
            displayName: displayName,
            mode: mode
        )
    }

    @discardableResult
    func signInWithGoogle(
        mode: AccountAuthenticationMode = .createIfNeeded
    ) async -> Bool {
        guard !isWorking else { return false }
        errorMessage = nil

        #if canImport(GoogleSignIn)
        guard let clientID = Self.configuredBundleValue("GIDClientID"),
              let serverClientID = Self.configuredBundleValue("GIDServerClientID") else {
            errorMessage = "Google Sign-In still needs its iOS and server client IDs."
            return false
        }
        guard let presenter = Self.presentingViewController() else {
            errorMessage = "Koala could not open Google Sign-In. Please try again."
            return false
        }

        isWorking = true
        do {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(
                clientID: clientID,
                serverClientID: serverClientID
            )
            let identityToken = try await Self.googleIdentityToken(presenting: presenter)
            isWorking = false
            return await exchangeProviderToken(
                provider: .google,
                identityToken: identityToken,
                displayName: nil,
                mode: mode
            )
        } catch {
            isWorking = false
            if !Self.isCancellation(error) {
                errorMessage = "Google Sign-In could not be completed. Please try again."
            }
            return false
        }
        #else
        errorMessage = "Google Sign-In is not included in this build."
        return false
        #endif
    }

    func signOut() async {
        let storedRefreshToken = tokenStore.load()
        let currentAccessToken = accessToken
        clearLocalSession()

        guard let configuration,
              let storedRefreshToken,
              let currentAccessToken else { return }

        do {
            var request = try makeRequest(
                configuration: configuration,
                path: "/v1/auth/logout",
                method: "POST"
            )
            request.setValue(
                "Bearer \(currentAccessToken)",
                forHTTPHeaderField: "Authorization"
            )
            request.httpBody = try JSONEncoder().encode(
                RefreshRequest(refreshToken: storedRefreshToken)
            )
            _ = try await data(for: request, expectedStatus: 204...204)
        } catch {
            // The local credential is already removed. A stale server session expires
            // automatically and cannot restore on this device without the refresh token.
        }
    }

    func deleteAccount() async {
        guard !isWorking else { return }
        errorMessage = nil
        isWorking = true
        defer { isWorking = false }

        do {
            let token = try await validAccessToken()
            guard let configuration else {
                throw AccountSessionError.notConfigured
            }
            var request = try makeRequest(
                configuration: configuration,
                path: "/v1/account",
                method: "DELETE"
            )
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            _ = try await data(for: request, expectedStatus: 204...204)
            clearLocalSession()
        } catch {
            errorMessage = Self.userMessage(for: error)
        }
    }

    func handleGoogleRedirect(_ url: URL) -> Bool {
        #if canImport(GoogleSignIn)
        return GIDSignIn.sharedInstance.handle(url)
        #else
        return false
        #endif
    }

    func clearError() {
        errorMessage = nil
    }

    func authorizedRequest(
        path: String,
        method: String = "GET"
    ) async throws -> URLRequest {
        let token = try await validAccessToken()
        guard let configuration else {
            throw AccountSessionError.notConfigured
        }
        var request = try makeRequest(
            configuration: configuration,
            path: path,
            method: method
        )
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return request
    }

    @discardableResult
    func exchangeProviderToken(
        provider: AccountProvider,
        identityToken: String,
        displayName: String?,
        mode: AccountAuthenticationMode
    ) async -> Bool {
        guard !isWorking else { return false }
        errorMessage = nil
        isWorking = true
        defer { isWorking = false }

        do {
            guard let configuration else {
                throw AccountSessionError.notConfigured
            }
            var request = try makeRequest(
                configuration: configuration,
                path: "/v1/auth/provider",
                method: "POST"
            )
            request.httpBody = try JSONEncoder().encode(
                ProviderRequest(
                    provider: provider.rawValue,
                    identityToken: identityToken,
                    displayName: displayName,
                    accountMode: mode.rawValue
                )
            )
            let data = try await data(for: request, expectedStatus: 200...201)
            try apply(try Self.decoder.decode(AuthEnvelope.self, from: data))
            return true
        } catch {
            errorMessage = Self.userMessage(for: error)
            return false
        }
    }

    private func refresh(using refreshToken: String) async throws {
        guard let configuration else {
            throw AccountSessionError.notConfigured
        }
        var request = try makeRequest(
            configuration: configuration,
            path: "/v1/auth/refresh",
            method: "POST"
        )
        request.httpBody = try JSONEncoder().encode(
            RefreshRequest(refreshToken: refreshToken)
        )
        let data = try await data(for: request, expectedStatus: 200...200)
        try apply(try Self.decoder.decode(AuthEnvelope.self, from: data))
    }

    private func validAccessToken() async throws -> String {
        if let accessToken,
           let accessTokenExpiresAt,
           accessTokenExpiresAt.timeIntervalSinceNow > 30 {
            return accessToken
        }
        guard let refreshToken = tokenStore.load() else {
            throw AccountSessionError.signedOut
        }
        try await refresh(using: refreshToken)
        guard let accessToken else {
            throw AccountSessionError.signedOut
        }
        return accessToken
    }

    private func apply(_ envelope: AuthEnvelope) throws {
        try tokenStore.save(envelope.tokens.refreshToken)
        user = envelope.user
        accessToken = envelope.tokens.accessToken
        accessTokenExpiresAt = Date().addingTimeInterval(
            TimeInterval(envelope.tokens.expiresIn)
        )
        errorMessage = nil
    }

    private func clearLocalSession() {
        tokenStore.delete()
        user = nil
        accessToken = nil
        accessTokenExpiresAt = nil
        errorMessage = nil
    }

    private func makeRequest(
        configuration: AccountAPIConfiguration,
        path: String,
        method: String
    ) throws -> URLRequest {
        guard let url = URL(string: path, relativeTo: configuration.baseURL)?.absoluteURL else {
            throw AccountSessionError.notConfigured
        }
        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalAndRemoteCacheData,
            timeoutInterval: 15
        )
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(
            installationID.uuidString.lowercased(),
            forHTTPHeaderField: "X-Koala-Install-ID"
        )
        return request
    }

    private func data(
        for request: URLRequest,
        expectedStatus: ClosedRange<Int>
    ) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AccountSessionError.unavailable
        }
        guard expectedStatus.contains(httpResponse.statusCode) else {
            if let envelope = try? Self.decoder.decode(APIErrorEnvelope.self, from: data) {
                throw AccountSessionError.server(
                    code: envelope.code,
                    message: envelope.error
                )
            }
            throw AccountSessionError.unavailable
        }
        return data
    }

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    private static func configuredBundleValue(_ key: String) -> String? {
        guard let rawValue = Bundle.main.object(forInfoDictionaryKey: key) as? String else {
            return nil
        }
        let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty,
              !value.hasPrefix("$("),
              !value.contains("REPLACE") else {
            return nil
        }
        return value
    }

    private static func presentingViewController() -> UIViewController? {
        let root = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .rootViewController
        return topViewController(from: root)
    }

    private static func topViewController(from root: UIViewController?) -> UIViewController? {
        if let presented = root?.presentedViewController {
            return topViewController(from: presented)
        }
        if let navigation = root as? UINavigationController {
            return topViewController(from: navigation.visibleViewController)
        }
        if let tab = root as? UITabBarController {
            return topViewController(from: tab.selectedViewController)
        }
        return root
    }

    #if canImport(GoogleSignIn)
    private static func googleIdentityToken(
        presenting viewController: UIViewController
    ) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            GIDSignIn.sharedInstance.signIn(withPresenting: viewController) { result, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let token = result?.user.idToken?.tokenString, !token.isEmpty else {
                    continuation.resume(throwing: AccountSessionError.missingProviderToken)
                    return
                }
                continuation.resume(returning: token)
            }
        }
    }

    private static func isCancellation(_ error: Error) -> Bool {
        let nsError = error as NSError
        return nsError.domain == kGIDSignInErrorDomain
            && nsError.code == GIDSignInError.canceled.rawValue
    }
    #else
    private static func isCancellation(_ error: Error) -> Bool { false }
    #endif

    private static func userMessage(for error: Error) -> String {
        guard let sessionError = error as? AccountSessionError else {
            return "Koala could not reach the account service. Please try again."
        }
        switch sessionError {
        case .notConfigured:
            return "Account sign-in is not configured in this build yet."
        case .signedOut:
            return "Please sign in again to continue."
        case .missingProviderToken:
            return "The sign-in provider did not return an identity token."
        case .unavailable:
            return "Koala could not reach the account service. Please try again."
        case .server(let code, let message):
            if code == "invalid_provider_token" {
                return "The sign-in provider could not verify this sign-in."
            }
            if code == "auth_not_configured" {
                return "Account sign-in is still being configured."
            }
            if code == "account_not_found" {
                return "No Koala account found. Complete onboarding to create one."
            }
            return message
        }
    }
}

enum AccountAuthenticationMode: String, Sendable {
    case existingAccount = "existing_only"
    case createIfNeeded = "create_if_needed"
}

enum AccountProvider: String, Sendable {
    case apple
    case google
}

struct AccountAPIConfiguration: Equatable, Sendable {
    let baseURL: URL

    static func fromMainBundle() -> AccountAPIConfiguration? {
        guard let rawValue = Bundle.main.object(
            forInfoDictionaryKey: "ACCOUNT_API_ENDPOINT"
        ) as? String else {
            return nil
        }
        let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty,
              !value.hasPrefix("$("),
              let url = URL(string: value),
              url.scheme == "https",
              url.host != nil else {
            return nil
        }
        return AccountAPIConfiguration(baseURL: url)
    }
}

protocol RefreshTokenStore: Sendable {
    func load() -> String?
    func save(_ token: String) throws
    func delete()
}

struct KeychainRefreshTokenStore: RefreshTokenStore {
    private let service = "com.vascodegraaff.koala.sleeptracker.account"
    private let account = "refresh-token"

    func load() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    func save(_ token: String) throws {
        guard let data = token.data(using: .utf8) else {
            throw AccountSessionError.unavailable
        }
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let updateStatus = SecItemUpdate(
            baseQuery as CFDictionary,
            attributes as CFDictionary
        )
        if updateStatus == errSecItemNotFound {
            var insert = baseQuery
            attributes.forEach { insert[$0.key] = $0.value }
            guard SecItemAdd(insert as CFDictionary, nil) == errSecSuccess else {
                throw AccountSessionError.unavailable
            }
        } else if updateStatus != errSecSuccess {
            throw AccountSessionError.unavailable
        }
    }

    func delete() {
        SecItemDelete(baseQuery as CFDictionary)
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}

private struct ProviderRequest: Encodable {
    let provider: String
    let identityToken: String
    let displayName: String?
    let accountMode: String

    private enum CodingKeys: String, CodingKey {
        case provider
        case identityToken = "id_token"
        case displayName = "display_name"
        case accountMode = "account_mode"
    }
}

private struct RefreshRequest: Encodable {
    let refreshToken: String

    private enum CodingKeys: String, CodingKey {
        case refreshToken = "refresh_token"
    }
}

private struct AuthEnvelope: Decodable {
    let user: KoalaAccountUser
    let tokens: Tokens

    struct Tokens: Decodable {
        let accessToken: String
        let refreshToken: String
        let expiresIn: Int

        private enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case refreshToken = "refresh_token"
            case expiresIn = "expires_in"
        }
    }
}

private struct APIErrorEnvelope: Decodable {
    let error: String
    let code: String
}

private enum AccountSessionError: Error {
    case notConfigured
    case signedOut
    case missingProviderToken
    case unavailable
    case server(code: String, message: String)
}
