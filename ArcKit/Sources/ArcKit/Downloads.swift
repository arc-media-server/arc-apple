import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Downloads (/api/v1/downloads, arc-media-server docs/DOWNLOADS-OFFLINE-API.md): the server
// prepares a film's or episode's original file, or a smaller copy it converts (a quality preset),
// and a bundle of its artwork; the app fetches them by range, checks size and SHA-256, and keeps
// them for watching offline.

/// A smaller copy the server can make for a download (`GET /capabilities`' `download_qualities`):
/// an H.264 MP4 no taller than `maxHeight`, its video at most `videoKbps`, with one stereo track.
public struct DownloadQuality: Codable, Sendable, Hashable, Identifiable {
    /// What to send as `quality` ("1080p", "720p", "480p"): a token, never translated.
    public let id: String
    @Default<Defaults.Zero> public var maxHeight: Int
    @Default<Defaults.Zero> public var videoKbps: Int

    public init(id: String, maxHeight: Int, videoKbps: Int) {
        self.id = id
        self.maxHeight = maxHeight
        self.videoKbps = videoKbps
    }

    /// Stereo AAC alongside the picture, as the server encodes it (an estimate).
    public static let audioKbps = 160

    /// About how big a copy of `durationMs` would be at most. The server reports the real size
    /// once it has made it; a quiet picture comes out smaller.
    public func estimatedBytes(durationMs: Int64) -> Int64 {
        guard videoKbps > 0, durationMs > 0 else { return 0 }
        return Int64(videoKbps + Self.audioKbps) * 1000 / 8 * durationMs / 1000
    }

    /// The presets worth offering for a picture `sourceHeight` tall, biggest first: none taller
    /// than the source (the server doesn't enlarge, so they'd be another copy of the same size),
    /// though the one at the source's own height stays, since it still makes the file smaller.
    /// Every preset when the height isn't known.
    public static func offered(_ all: [DownloadQuality], sourceHeight: Int?) -> [DownloadQuality] {
        let sorted = all.filter { $0.maxHeight > 0 }.sorted { $0.maxHeight > $1.maxHeight }
        guard let h = sourceHeight, h > 0 else { return sorted }
        let fitting = sorted.filter { $0.maxHeight <= h + h / 20 }
        return fitting.isEmpty ? Array(sorted.suffix(1)) : fitting
    }
}

/// A download the server is preparing or has prepared for this profile and device.
public struct DownloadRecord: Codable, Sendable, Hashable, Identifiable {
    public let id: String
    @Default<Defaults.Empty> public var itemId: String
    @Default<Defaults.Zero64> public var fileId: Int64
    /// preparing, ready or failed.
    @Default<Defaults.Empty> public var state: String
    @Default<Defaults.Empty> public var reasonCode: String
    @Default<Defaults.Empty> public var revision: String
    @Default<Defaults.Empty> public var sha256: String
    @Default<Defaults.Zero64> public var size: Int64
    @Default<Defaults.Zero64> public var createdAt: Int64
    /// original or converted; a converted one names its preset.
    @Default<Defaults.Empty> public var mode: String
    public var quality: String?
    /// How far the server has got making a converted copy, 0–99 while preparing (99 while it
    /// checks the file), 100 once ready. Absent for originals, queued or failed work and older
    /// servers.
    public var progressPercent: Int?

    public var ready: Bool { state == "ready" }
    public var failed: Bool { state == "failed" }
}

/// What a ready download holds: the title as it was when prepared and the files to fetch.
public struct DownloadManifest: Codable, Sendable, Hashable {
    public struct Asset: Codable, Sendable, Hashable, Identifiable {
        public let id: String
        /// media, poster, backdrop, logo or subtitle.
        @Default<Defaults.Empty> public var role: String
        /// Server-relative and signed in with the same token.
        @Default<Defaults.Empty> public var url: String
        @Default<Defaults.Empty> public var mediaType: String
        @Default<Defaults.Zero64> public var size: Int64
        @Default<Defaults.Empty> public var sha256: String
        public var language: String?
        @Default<Defaults.False> public var forced: Bool
        @Default<Defaults.False> public var hearingImpaired: Bool
    }

    public struct Title: Codable, Sendable, Hashable {
        public let id: String
        @Default<Defaults.Empty> public var kind: String
        @Default<Defaults.Empty> public var title: String
        public var overview: String?
        public var year: Int?
        public var seriesId: String?
        public var seriesTitle: String?
        public var season: Int?
        public var episode: Int?
        @Default<Defaults.Zero64> public var durationMs: Int64
        public var container: String?
    }

    public struct Unavailable: Codable, Sendable, Hashable {
        @Default<Defaults.Empty> public var role: String
        @Default<Defaults.Empty> public var reasonCode: String
        public var language: String?
    }

    @Default<Defaults.Empty> public var downloadId: String
    @Default<Defaults.Empty> public var revision: String
    @Default<Defaults.Empty> public var serverId: String
    @Default<Defaults.Empty> public var profileId: String
    @Default<Defaults.Empty> public var mode: String
    /// The preset of a converted copy.
    public var quality: String?
    public let item: Title
    @Default<Defaults.List<Asset>> public var assets: [Asset]
    @Default<Defaults.List<Unavailable>> public var unavailable: [Unavailable]

    /// The file to keep: the original, or the converted copy.
    public var media: Asset? { assets.first { $0.role == "media" } }
    public var poster: Asset? { assets.first { $0.role == "poster" } }
}

private struct PrepareBody: Encodable {
    let itemId: String
    let fileId: Int64
    let mode: String
    /// Only for a converted copy.
    let quality: String?
    let idempotencyKey: String
}

public extension ArcAPI {
    /// Asks the server to prepare `fileId` of `itemId`: the original, or a copy converted to the
    /// `quality` preset. The same key answers with the same record.
    func prepareDownload(itemId: String, fileId: Int64, key: String, quality: String? = nil) async throws -> DownloadRecord {
        try await sendJSON("POST", "downloads", PrepareBody(itemId: itemId, fileId: fileId, mode: quality == nil ? "original" : "converted",
                                                           quality: quality, idempotencyKey: key))
    }

    func download(_ id: String) async throws -> DownloadRecord {
        try await get("downloads/\(enc(id))", route: "downloads/{id}")
    }

    func downloadManifest(_ id: String) async throws -> DownloadManifest {
        try await get("downloads/\(enc(id))/manifest", route: "downloads/{id}/manifest")
    }

    /// Lets the server forget the record and its copies (never the original, nor this device's
    /// files). An unknown record is already released.
    func releaseDownload(_ id: String) async throws {
        let route = "downloads/{id}"
        let (status, data) = try await raw("DELETE", "downloads/\(enc(id))", route: route)
        guard (200...299).contains(status) || status == 404 else { throw failure(status, data, route) }
    }

    /// A request for an asset from byte `offset` (to `offset + length - 1` when a length is given),
    /// with the sign-in header; nil if the asset's address can't be read.
    func downloadAssetRequest(_ asset: DownloadManifest.Asset, from offset: Int64, length: Int64? = nil) -> URLRequest? {
        guard let url = assetURL(asset.url) else { return nil }
        var request = URLRequest(url: url)
        for (k, v) in authorization { request.setValue(v, forHTTPHeaderField: k) }
        if offset > 0 || length != nil {
            let end = length.map { String(offset + $0 - 1) } ?? ""
            request.setValue("bytes=\(offset)-\(end)", forHTTPHeaderField: "Range")
        }
        request.timeoutInterval = 120
        return request
    }

    /// The manifest's server-relative address under this server (with or without /api/v1).
    internal func assetURL(_ path: String) -> URL? {
        var base = baseURL.absoluteString
        while base.hasSuffix("/") { base.removeLast() }
        if path.hasPrefix("http://") || path.hasPrefix("https://") { return nil }
        if path.hasPrefix("/api/") { return URL(string: base + path) }
        let trimmed = path.hasPrefix("/") ? String(path.dropFirst()) : path
        return URL(string: base + "/api/v1/" + trimmed)
    }
}

/// What to do with one range answer for a partly fetched file.
public enum TransferStep: Equatable, Sendable {
    /// The bytes continue the partial file: add them.
    case append
    /// The whole file came back: it replaces the partial one.
    case replace
    /// The partial file already holds everything.
    case complete
    /// The answer doesn't follow on: throw the partial file away and start again.
    case restart
    /// The server is busy: ask again after this many seconds.
    case wait(Double)
    /// The prepared copy has changed or gone: release it and prepare again.
    case reprepare
    /// The sign-in has ended.
    case signedOut
    /// The profile may no longer download, or the record is unknown.
    case refused
    /// Anything else: try again later.
    case failed

    /// `partial` is how many bytes are kept; `expected` the asset's size.
    public static func decide(status: Int, contentRange: String?, partial: Int64, expected: Int64, retryAfter: String?) -> TransferStep {
        switch status {
        case 206:
            guard let range = ContentRange(contentRange), let start = range.start else { return .restart }
            if let total = range.total, expected > 0, total != expected { return .reprepare }
            return start == partial ? .append : .restart
        case 200:
            return .replace
        case 416:
            // "bytes */size": the file is that long. Holding all of it means it's done.
            let total = ContentRange(contentRange)?.total ?? expected
            if expected > 0, total != expected { return .reprepare }
            return partial == total ? .complete : .restart
        case 429, 503:
            return .wait(retryAfter.flatMap(Double.init).map { min(max($0, 1), 60) } ?? 3)
        case 409:
            return .reprepare
        case 401:
            return .signedOut
        case 403, 404:
            return .refused
        default:
            return .failed
        }
    }
}

/// A Content-Range header: "bytes 100-199/1000" or "bytes */1000".
public struct ContentRange: Equatable, Sendable {
    public var start: Int64?
    public var end: Int64?
    public var total: Int64?

    public init?(_ header: String?) {
        guard let header, header.lowercased().hasPrefix("bytes ") else { return nil }
        let body = header.dropFirst(6).trimmingCharacters(in: .whitespaces)
        let parts = body.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        total = Int64(parts[1])
        if parts[0] != "*" {
            let bounds = parts[0].split(separator: "-", maxSplits: 1)
            guard bounds.count == 2, let s = Int64(bounds[0]), let e = Int64(bounds[1]), e >= s else { return nil }
            start = s
            end = e
        }
    }
}

/// How long to wait before asking again whether a download is prepared: soon at first, then
/// less often, never more than half a minute.
public enum DownloadPolling {
    public static func delay(attempt: Int) -> Double {
        let steps: [Double] = [1, 2, 3, 5, 8, 13, 20]
        return attempt < steps.count ? steps[max(0, attempt)] : 30
    }

    /// While the server reports a conversion's progress, ask often enough for the bar to move
    /// (at most every 5 seconds).
    public static func delay(attempt: Int, converting: Bool) -> Double {
        converting ? min(5, delay(attempt: attempt)) : delay(attempt: attempt)
    }
}

/// A title kept on this device, with what's needed to list and play it offline.
public struct OfflineTitle: Codable, Sendable, Hashable, Identifiable {
    public enum Phase: String, Codable, Sendable {
        case preparing, queued, downloading, paused, verifying, available, failed
    }

    /// This device's own id for it (the file names start with it).
    public let id: String
    /// Which server and profile it belongs to: only that profile's list shows it.
    public var server: String
    public var profileId: String
    public var itemId: String
    public var fileId: Int64
    /// The preset of a converted copy; nil for the original.
    public var quality: String?
    public var downloadId: String?
    public var revision: String?
    public var title: String
    public var kind: String
    public var seriesTitle: String?
    public var season: Int?
    public var episode: Int?
    public var year: Int?
    public var overview: String?
    public var durationMs: Int64
    /// The file's size and digest from the manifest (the original's, or the converted copy's).
    public var size: Int64
    public var sha256: String?
    public var phase: Phase
    /// Bytes held so far.
    public var received: Int64
    /// The file names (in the downloads folder) once fetched.
    public var mediaFile: String?
    public var posterFile: String?
    /// How far the server has got making a converted copy (0–100), while it's being made.
    public var convertPercent: Int?
    /// Why it stopped, as a reason the screen can put in words.
    public var problem: String?
    /// Where it was left off on this device (offline watch state stays here).
    public var positionMs: Int64
    public var added: Date

    public init(id: String, server: String, profileId: String, itemId: String, fileId: Int64, title: String,
                kind: String, quality: String? = nil, seriesTitle: String? = nil, season: Int? = nil, episode: Int? = nil, year: Int? = nil,
                durationMs: Int64 = 0, size: Int64 = 0, added: Date = Date()) {
        self.id = id
        self.server = server
        self.profileId = profileId
        self.itemId = itemId
        self.fileId = fileId
        self.title = title
        self.kind = kind
        self.quality = quality
        self.seriesTitle = seriesTitle
        self.season = season
        self.episode = episode
        self.year = year
        self.durationMs = durationMs
        self.size = size
        self.phase = .preparing
        self.received = 0
        self.positionMs = 0
        self.added = added
    }

    /// How far through fetching, 0 to 1.
    public var fraction: Double {
        guard size > 0 else { return 0 }
        return min(1, Double(received) / Double(size))
    }

    /// How far the server has got making the copy, 0 to 1, while it's being made and says so.
    public var convertFraction: Double? {
        guard phase == .preparing, let p = convertPercent else { return nil }
        return Double(min(100, max(0, p))) / 100
    }

    public var isEpisode: Bool { kind == "episode" }

    /// Still to fetch (or being fetched).
    public var pending: Bool { [.preparing, .queued, .downloading, .verifying].contains(phase) }

    /// Takes in the title as the server prepared it.
    public mutating func apply(_ manifest: DownloadManifest) {
        let t = manifest.item
        if !t.title.isEmpty { title = t.title }
        if !t.kind.isEmpty { kind = t.kind }
        seriesTitle = t.seriesTitle ?? seriesTitle
        season = t.season ?? season
        episode = t.episode ?? episode
        year = t.year ?? year
        overview = t.overview ?? overview
        if t.durationMs > 0 { durationMs = t.durationMs }
        revision = manifest.revision
        if let media = manifest.media {
            size = media.size
            sha256 = media.sha256.lowercased()
        }
    }
}

/// The device's list of downloads, oldest first.
public struct OfflineIndex: Codable, Sendable, Equatable {
    public var titles: [OfflineTitle] = []

    public init(titles: [OfflineTitle] = []) { self.titles = titles }

    /// What this server's profile has (another profile's are kept, but not shown).
    public func titles(server: String, profileId: String) -> [OfflineTitle] {
        titles.filter { $0.server == server && $0.profileId == profileId }
    }

    /// The download of this file, if the profile has one.
    public func title(server: String, profileId: String, itemId: String) -> OfflineTitle? {
        titles.first { $0.server == server && $0.profileId == profileId && $0.itemId == itemId }
    }

    /// The next one waiting to be fetched.
    public var next: OfflineTitle? {
        titles.first { $0.phase == .queued || $0.phase == .preparing }
    }

    public mutating func update(_ id: String, _ change: (inout OfflineTitle) -> Void) {
        guard let i = titles.firstIndex(where: { $0.id == id }) else { return }
        change(&titles[i])
    }
}

/// Whether a file of `needed` bytes fits, leaving room for the system: a tenth of the free
/// space, at least 200 MB and at most 1 GB.
public func downloadFits(needed: Int64, free: Int64) -> Bool {
    let spare = min(Int64(1_000_000_000), max(free / 10, 200_000_000))
    return needed > 0 && free - needed >= spare
}
