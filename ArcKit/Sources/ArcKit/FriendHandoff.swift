import Foundation

/// A short-lived invitation handoff from a friend already signed in on an Arc HTTPS origin.
public struct FriendHandoff: Identifiable, Sendable {
    public let id = UUID()
    public let server: URL
    public let code: String

    public init?(url: URL) {
        guard let link = URLComponents(url: url, resolvingAgainstBaseURL: false),
              link.scheme == "arcmediaserver", link.host == "friend-handoff",
              link.user == nil, link.password == nil, link.port == nil,
              link.path.isEmpty, link.fragment == nil, let query = link.queryItems, query.count == 2,
              let address = query.first(where: { $0.name == "server" })?.value,
              let code = query.first(where: { $0.name == "code" })?.value,
              code.utf8.count == 43,
              code.utf8.allSatisfy({ (65...90).contains($0) || (97...122).contains($0) ||
                  (48...57).contains($0) || $0 == 45 || $0 == 95 }),
              !address.contains(where: \.isWhitespace),
              let origin = URLComponents(string: address), origin.scheme == "https",
              let host = origin.host, !host.isEmpty,
              origin.user == nil, origin.password == nil,
              origin.path.isEmpty, origin.query == nil, origin.fragment == nil,
              let server = origin.url else { return nil }
        self.server = server
        self.code = code
    }
}
