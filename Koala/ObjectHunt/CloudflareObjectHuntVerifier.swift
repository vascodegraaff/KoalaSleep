import Foundation
import UIKit

protocol ObjectHuntPhotoVerifying: Sendable {
    func verify(
        photoData: Data,
        target: ObjectHuntTarget
    ) async -> ObjectHuntRemoteVerificationResult
}

enum ObjectHuntRemoteVerificationResult: Equatable, Sendable {
    case matched(description: String)
    case notMatched(reason: String)
    case unavailable(reason: String)

    var questCompletionOutcome: WakeQuestVerificationOutcome? {
        switch self {
        case .matched:
            .verifiedOnline
        case .notMatched:
            nil
        case .unavailable:
            .bypassedUnavailable
        }
    }

    func questCompletionOutcome(
        for target: ObjectHuntTarget
    ) -> WakeQuestVerificationOutcome? {
        if target == .madeBed, case .unavailable = self {
            return nil
        }
        return questCompletionOutcome
    }
}

struct CloudflareObjectHuntConfiguration: Equatable, Sendable {
    let endpoint: URL
    let requestTimeout: TimeInterval

    init(endpoint: URL, requestTimeout: TimeInterval = 15) {
        self.endpoint = endpoint
        self.requestTimeout = requestTimeout
    }

    static func fromMainBundle() -> CloudflareObjectHuntConfiguration? {
        guard let rawEndpoint = Bundle.main.object(
            forInfoDictionaryKey: "QUEST_VERIFICATION_ENDPOINT"
        ) as? String else {
            return nil
        }

        let endpointString = rawEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !endpointString.isEmpty,
              !endpointString.hasPrefix("$("),
              let endpoint = URL(string: endpointString),
              endpoint.scheme == "https"
        else {
            return nil
        }

        return CloudflareObjectHuntConfiguration(endpoint: endpoint)
    }
}

/// Sends only the deliberate shutter photo to Koala's Cloudflare verification
/// endpoint. The photo is resized in memory and is never written to local storage.
/// The Worker owns the Gemini prompt, model selection, and Google credential.
struct CloudflareObjectHuntVerifier: ObjectHuntPhotoVerifying {
    private let configuration: CloudflareObjectHuntConfiguration?
    private let installationID: UUID
    private let session: URLSession

    init(
        configuration: CloudflareObjectHuntConfiguration? = .fromMainBundle(),
        installationID: UUID? = nil,
        session: URLSession = .shared
    ) {
        self.configuration = configuration
        self.installationID = installationID ?? KoalaInstallationIdentifier.current()
        self.session = session
    }

    func verify(
        photoData: Data,
        target: ObjectHuntTarget
    ) async -> ObjectHuntRemoteVerificationResult {
        guard let configuration else {
            return .unavailable(reason: "Cloud verification is not configured.")
        }

        guard let uploadData = await Self.prepareJPEGForUpload(photoData) else {
            return .unavailable(reason: "Koala could not prepare the photo for verification.")
        }

        do {
            var request = URLRequest(
                url: configuration.endpoint,
                cachePolicy: .reloadIgnoringLocalAndRemoteCacheData,
                timeoutInterval: configuration.requestTimeout
            )
            request.httpMethod = "POST"
            request.allowsCellularAccess = true
            request.allowsConstrainedNetworkAccess = true
            request.allowsExpensiveNetworkAccess = true
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(
                installationID.uuidString.lowercased(),
                forHTTPHeaderField: "X-Koala-Install-ID"
            )
            request.httpBody = try Self.requestBody(photoData: uploadData, target: target)

            let (data, response) = try await session.data(for: request)
            try Task.checkCancellation()

            guard let httpResponse = response as? HTTPURLResponse else {
                return .unavailable(reason: "Cloud verification could not be reached.")
            }

            if let result = Self.parseResponse(data) {
                switch result {
                case .matched, .notMatched:
                    guard (200..<300).contains(httpResponse.statusCode) else {
                        return .unavailable(reason: "Cloud verification is unavailable right now.")
                    }
                    return result
                case .unavailable:
                    return result
                }
            }

            return .unavailable(reason: "Cloud verification returned an unreadable result.")
        } catch is CancellationError {
            return .unavailable(reason: "Verification was cancelled.")
        } catch {
            return .unavailable(reason: "Cloud verification is unavailable right now.")
        }
    }

    static func requestBody(
        photoData: Data,
        target: ObjectHuntTarget
    ) throws -> Data {
        let request = QuestVerificationRequest(
            target: target.rawValue,
            imageBase64: photoData.base64EncodedString()
        )
        return try JSONEncoder().encode(request)
    }

    static func parseResponse(_ data: Data) -> ObjectHuntRemoteVerificationResult? {
        guard let response = try? JSONDecoder().decode(QuestVerificationResponse.self, from: data) else {
            return nil
        }

        switch response.status {
        case .matched:
            let description = response.description?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let description, !description.isEmpty {
                return .matched(description: description)
            }
            return .matched(description: "matching object")
        case .notMatched:
            let reason = response.reason?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let reason, !reason.isEmpty {
                return .notMatched(reason: reason)
            }
            return .notMatched(reason: "The object was not clear enough.")
        case .unavailable:
            return .unavailable(
                reason: response.reason ?? "Cloud verification is unavailable right now."
            )
        }
    }

    private static func prepareJPEGForUpload(_ data: Data) async -> Data? {
        await Task.detached(priority: .userInitiated) {
            guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else {
                return nil
            }

            let maximumDimension: CGFloat = 768
            let longestSide = max(image.size.width, image.size.height)
            let scale = min(1, maximumDimension / longestSide)
            let targetSize = CGSize(
                width: max(1, (image.size.width * scale).rounded()),
                height: max(1, (image.size.height * scale).rounded())
            )
            let format = UIGraphicsImageRendererFormat()
            format.opaque = true
            format.scale = 1
            let rendered = UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: targetSize))
            }
            return rendered.jpegData(compressionQuality: 0.72)
        }.value
    }
}

private struct QuestVerificationRequest: Encodable {
    let target: String
    let imageBase64: String

    private enum CodingKeys: String, CodingKey {
        case target
        case imageBase64 = "image_base64"
    }
}

private struct QuestVerificationResponse: Decodable {
    enum Status: String, Decodable {
        case matched
        case notMatched = "not_matched"
        case unavailable
    }

    let status: Status
    let description: String?
    let reason: String?
    let requestID: String

    private enum CodingKeys: String, CodingKey {
        case status
        case description
        case reason
        case requestID = "request_id"
    }
}
