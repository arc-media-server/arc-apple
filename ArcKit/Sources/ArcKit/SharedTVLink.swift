#if canImport(CryptoKit)
import CryptoKit
import Foundation

/// Shared TV pairing. The hosted service receives pairing messages only. Claims go to the
/// confirmed Arc server with a temporary signature and without existing session credentials.
public final class SharedTVLink {
    public struct Attempt {
        fileprivate let key: P256.Signing.PrivateKey
        fileprivate let pairing: Pairing

        public var code: String { pairing.code }
        public var lifetime: Int { pairing.expiresIn }
        public var interval: Int { pairing.interval }
        public var qrText: String {
            "ARC-LINK:1:" + code + ":" + SharedTVLink.verification(key.publicKey.x963Representation)
        }
    }

    public struct Offer {
        public let server: URL
        fileprivate let origin: String
        fileprivate let id: String
    }

    public enum Poll { case waiting, slowDown, expired, offered(Offer) }

    fileprivate struct Pairing: Decodable {
        let code: String
        let requestId: String
        let pollSecret: String
        let expiresIn: Int
        let interval: Int
    }

    private struct Offered: Decodable { let origin: String; let offerId: String }
    private struct Challenge: Decodable { let challenge: String }
    private struct Claim: Decodable { let token: String }
    private struct InvalidPairing: Error {}

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest,
                        completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    private let service: URL
    private let session: URLSession

    public init(service: URL) {
        self.service = service
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 12
        session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
    }

    deinit { session.invalidateAndCancel() }

    public func start(device: String) async throws -> Attempt {
        guard Self.serverOrigin(service.absoluteString) != nil else { throw InvalidPairing() }
        let cleaned = device.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = !cleaned.isEmpty && cleaned.utf8.count <= 80 &&
            cleaned.rangeOfCharacter(from: .controlCharacters) == nil ? cleaned : "Apple TV"
        for _ in 0..<3 {
            let key = P256.Signing.PrivateKey()
            let publicKey = key.publicKey.x963Representation
            let (status, data) = try await post(service, "/v1/pairings/start",
                ["public_key": Self.hex(publicKey), "device": label, "format": "numeric"])
            if status == 409 { continue }
            guard status == 201 else { throw InvalidPairing() }
            let pairing = try Self.decode(Pairing.self, data)
            guard pairing.code == Self.numericCode(publicKey), Self.identifier(pairing.requestId),
                  Self.identifier(pairing.pollSecret), (1...300).contains(pairing.expiresIn),
                  (1...60).contains(pairing.interval) else { throw InvalidPairing() }
            return Attempt(key: key, pairing: pairing)
        }
        throw InvalidPairing()
    }

    public func poll(_ attempt: Attempt) async throws -> Poll {
        let (status, data) = try await post(service, "/v1/pairings/poll", [
            "request_id": attempt.pairing.requestId, "poll_secret": attempt.pairing.pollSecret,
        ])
        switch status {
        case 202: return .waiting
        case 404: return .expired
        case 429, 503: return .slowDown
        case 200:
            let offer = try Self.decode(Offered.self, data)
            guard let server = Self.serverOrigin(offer.origin), Self.identifier(offer.offerId)
            else { throw InvalidPairing() }
            return .offered(Offer(server: server, origin: offer.origin, id: offer.offerId))
        default: throw InvalidPairing()
        }
    }

    public func claim(_ attempt: Attempt, offer: Offer) async throws -> (token: String, status: AuthStatus) {
        let route = "/api/v1/auth/link/shared/"
        let (status, data) = try await post(offer.server, route + "challenge", ["offer_id": offer.id])
        guard status == 200 else { throw InvalidPairing() }
        let challenge = try Self.decode(Challenge.self, data).challenge
        guard Self.identifier(challenge) else { throw InvalidPairing() }
        let message = Self.claimMessage(offer.origin, attempt.pairing.requestId, offer.id, challenge)
        let signature = try attempt.key.signature(for: message).derRepresentation
        let (claimStatus, claimData) = try await post(offer.server, route + "claim",
            ["offer_id": offer.id, "signature": Self.hex(signature)])
        guard claimStatus == 200 else { throw InvalidPairing() }
        let token = try Self.decode(Claim.self, claimData).token
        guard !token.isEmpty else { throw InvalidPairing() }
        let answer = try await ArcAPI(baseURL: offer.server, session: session, token: { token }).authStatus()
        guard answer.signedIn else { throw InvalidPairing() }
        return (token, answer)
    }

    private func post(_ origin: URL, _ path: String, _ body: [String: String]) async throws -> (Int, Data) {
        guard let url = URL(string: origin.absoluteString + path) else { throw InvalidPairing() }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(body)
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw InvalidPairing() }
        var data = Data()
        for try await byte in bytes {
            guard data.count < 8192 else { throw InvalidPairing() }
            data.append(byte)
        }
        return (http.statusCode, data)
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(type, from: data)
    }

    public static func serverOrigin(_ value: String?) -> URL? {
        guard let value, let components = URLComponents(string: value), components.scheme == "https",
              let host = components.host, host.range(of: #"^[a-z0-9.-]+\.[a-z][a-z0-9-]*$"#, options: .regularExpression) != nil,
              components.user == nil, components.password == nil, components.path.isEmpty,
              components.query == nil, components.fragment == nil else { return nil }
        var canonical = "https://" + host
        if let port = components.port {
            guard (1...65535).contains(port), port != 443 else { return nil }
            canonical += ":\(port)"
        }
        return canonical == value ? components.url : nil
    }

    private static func identifier(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    private static func hex<D: Sequence>(_ bytes: D) -> String where D.Element == UInt8 {
        bytes.map { String(format: "%02x", $0) }.joined()
    }

    static func verification(_ key: Data) -> String {
        let digest = SHA256.hash(data: Data("arc-device-verification-v1\n".utf8) + key)
        return hex(digest.prefix(6)).uppercased()
    }

    static func numericCode(_ key: Data) -> String {
        let digest = SHA256.hash(data: Data("arc-device-verification-v1\n".utf8) + key)
        let value = digest.prefix(6).reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        return String(format: "%08llu", value % 100_000_000)
    }

    static func claimMessage(_ origin: String, _ request: String, _ offer: String, _ challenge: String) -> Data {
        Data(["arc-device-claim-v1", origin, request, offer, challenge].joined(separator: "\n").utf8)
    }
}
#endif
