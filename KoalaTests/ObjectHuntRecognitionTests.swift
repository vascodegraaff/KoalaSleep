import XCTest
import UIKit
@testable import Koala

final class ObjectHuntRecognitionTests: XCTestCase {
    func testWorkerRequestContainsOnlyTargetAndJPEG() throws {
        let bodyData = try CloudflareObjectHuntVerifier.requestBody(
            photoData: Data([0xFF, 0xD8, 0xFF, 0x01]),
            target: .mug
        )
        let body = try XCTUnwrap(
            JSONSerialization.jsonObject(with: bodyData) as? [String: Any]
        )

        XCTAssertEqual(body["target"] as? String, "mug")
        XCTAssertTrue((body["image_base64"] as? String)?.hasPrefix("/9j/") == true)
        XCTAssertEqual(Set(body.keys), ["target", "image_base64"])
        XCTAssertNil(body["model"])
        XCTAssertNil(body["provider"])
        XCTAssertNil(body["api_key"])
    }

    func testMakeBedRequestUsesDedicatedWorkerTarget() throws {
        let bodyData = try CloudflareObjectHuntVerifier.requestBody(
            photoData: Data([0xFF, 0xD8, 0xFF, 0x01]),
            target: .madeBed
        )
        let body = try XCTUnwrap(
            JSONSerialization.jsonObject(with: bodyData) as? [String: Any]
        )

        XCTAssertEqual(body["target"] as? String, "made_bed")
    }

    func testWorkerMatchResponseCompletesOnlineAndAwardsXP() throws {
        let response = try responseData(
            status: "matched",
            description: "ceramic coffee mug"
        )

        let result = try XCTUnwrap(CloudflareObjectHuntVerifier.parseResponse(response))

        XCTAssertEqual(result, .matched(description: "ceramic coffee mug"))
        XCTAssertEqual(result.questCompletionOutcome, .verifiedOnline)
        XCTAssertTrue(try XCTUnwrap(result.questCompletionOutcome).awardsQuestXP)
    }

    func testWorkerRejectionKeepsQuestOpenForAnotherPhoto() throws {
        let response = try responseData(
            status: "not_matched",
            reason: "No mug is visible."
        )

        let result = try XCTUnwrap(CloudflareObjectHuntVerifier.parseResponse(response))

        XCTAssertEqual(result, .notMatched(reason: "No mug is visible."))
        XCTAssertNil(result.questCompletionOutcome)
    }

    func testWorkerUnavailablePassesWithoutQuestXP() throws {
        let response = try responseData(
            status: "unavailable",
            reason: "Cloud verification is temporarily unavailable."
        )

        let result = try XCTUnwrap(CloudflareObjectHuntVerifier.parseResponse(response))

        XCTAssertEqual(
            result,
            .unavailable(reason: "Cloud verification is temporarily unavailable.")
        )
        XCTAssertEqual(result.questCompletionOutcome, .bypassedUnavailable)
        XCTAssertFalse(result.questCompletionOutcome?.awardsQuestXP ?? true)
    }

    func testMakeBedUnavailableCompletesSilentlyWithoutQuestXP() throws {
        let response = try responseData(
            status: "unavailable",
            reason: "Cloud verification is temporarily unavailable."
        )
        let result = try XCTUnwrap(CloudflareObjectHuntVerifier.parseResponse(response))

        XCTAssertEqual(
            result.questCompletionOutcome(for: .madeBed),
            .bypassedUnavailable
        )
        XCTAssertFalse(
            try XCTUnwrap(
                result.questCompletionOutcome(for: .madeBed)
            ).awardsQuestXP
        )
        XCTAssertEqual(
            result.questCompletionOutcome(for: .book),
            .bypassedUnavailable
        )
    }

    func testMissingWorkerEndpointReturnsUnavailableWithoutUploading() async {
        let verifier = CloudflareObjectHuntVerifier(configuration: nil)

        let result = await verifier.verify(photoData: Data([0x00]), target: .book)

        XCTAssertEqual(result, .unavailable(reason: "Cloud verification is not configured."))
    }

    func testVerifierPostsCurrentTargetToConfiguredEndpoint() async throws {
        let endpoint = try XCTUnwrap(
            URL(string: "https://koala-quest-api.example/v1/quests/object-hunt/verify")
        )
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.protocolClasses = [ObjectHuntURLProtocolStub.self]
        let session = URLSession(configuration: sessionConfiguration)
        defer {
            ObjectHuntURLProtocolStub.requestHandler = nil
            session.invalidateAndCancel()
        }

        ObjectHuntURLProtocolStub.requestHandler = { request in
            XCTAssertEqual(request.url, endpoint)
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(
                request.value(forHTTPHeaderField: "Content-Type"),
                "application/json"
            )
            XCTAssertNotNil(request.value(forHTTPHeaderField: "X-Koala-Install-ID"))

            let bodyData = try objectHuntRequestBodyData(request)
            let body = try XCTUnwrap(
                JSONSerialization.jsonObject(with: bodyData) as? [String: Any]
            )
            XCTAssertEqual(body["target"] as? String, ObjectHuntTarget.soap.rawValue)
            XCTAssertNotNil(body["image_base64"] as? String)

            let response = try XCTUnwrap(
                HTTPURLResponse(
                    url: endpoint,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Type": "application/json"]
                )
            )
            let responseData = try JSONSerialization.data(withJSONObject: [
                "status": "matched",
                "description": "liquid hand soap",
                "request_id": UUID().uuidString,
            ])
            return (response, responseData)
        }

        let sourceImage = UIGraphicsImageRenderer(
            size: CGSize(width: 12, height: 12)
        ).image { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 12, height: 12))
        }
        let photoData = try XCTUnwrap(sourceImage.jpegData(compressionQuality: 0.9))
        let verifier = CloudflareObjectHuntVerifier(
            configuration: CloudflareObjectHuntConfiguration(endpoint: endpoint),
            installationID: UUID(),
            session: session
        )

        let result = await verifier.verify(photoData: photoData, target: .soap)

        XCTAssertEqual(result, .matched(description: "liquid hand soap"))
    }

    func testMainBundleUsesProductionWorkerEndpoint() throws {
        let configuration = try XCTUnwrap(
            CloudflareObjectHuntConfiguration.fromMainBundle()
        )

        XCTAssertEqual(configuration.endpoint.scheme, "https")
        XCTAssertEqual(configuration.endpoint.host, "koala-quest-api.vascoo.workers.dev")
        XCTAssertEqual(
            configuration.endpoint.path,
            "/v1/quests/object-hunt/verify"
        )
    }

    func testEveryAppTargetMatchesTheWorkerContract() {
        let workerTargets: Set<String> = [
            "toothbrush",
            "running_faucet",
            "shoes",
            "fridge",
            "keys",
            "mug",
            "mirror",
            "water_bottle",
            "dustpan",
            "toilet",
            "book",
            "lamp",
            "tv_remote",
            "front_door",
            "stove",
            "lotion_bottle",
            "soap",
            "plant",
            "plate",
            "towel",
            "backpack",
            "headphones",
            "shower",
            "tape",
            "made_bed",
        ]

        XCTAssertEqual(Set(ObjectHuntTarget.allCases.map(\.rawValue)), workerTargets)
    }

    private func responseData(
        status: String,
        description: String? = nil,
        reason: String? = nil
    ) throws -> Data {
        var response: [String: Any] = [
            "status": status,
            "request_id": UUID().uuidString,
        ]
        response["description"] = description
        response["reason"] = reason
        return try JSONSerialization.data(withJSONObject: response)
    }
}

private func objectHuntRequestBodyData(_ request: URLRequest) throws -> Data {
    if let body = request.httpBody {
        return body
    }

    let stream = try XCTUnwrap(request.httpBodyStream)
    stream.open()
    defer { stream.close() }

    var body = Data()
    var buffer = [UInt8](repeating: 0, count: 4_096)
    while true {
        let count = stream.read(&buffer, maxLength: buffer.count)
        if count < 0 {
            throw stream.streamError ?? URLError(.cannotDecodeRawData)
        }
        if count == 0 {
            break
        }
        body.append(contentsOf: buffer.prefix(count))
    }
    return body
}

private final class ObjectHuntURLProtocolStub: URLProtocol {
    nonisolated(unsafe) static var requestHandler: (
        (URLRequest) throws -> (HTTPURLResponse, Data)
    )?

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let handler = Self.requestHandler else {
            client?.urlProtocol(
                self,
                didFailWithError: URLError(.badServerResponse)
            )
            return
        }

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(
                self,
                didReceive: response,
                cacheStoragePolicy: .notAllowed
            )
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
