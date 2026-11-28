import ArcKit
import CryptoKit
import Foundation
import UIKit

/// Downloads kept on this iPhone or iPad for watching without a connection: the original file
/// of a film or episode, as the server prepared it (arc-media-server docs/DOWNLOADS-OFFLINE-API.md),
/// with its poster. One fetch at a time, in pieces that can be resumed; each file's size and
/// SHA-256 are checked before it shows as downloaded. They live in Application Support (not in
/// backups) and belong to the server and profile that downloaded them: another profile's are kept
/// but not shown. Watch state while offline stays on this device (Arc has no offline sync yet).
@MainActor
@Observable
final class DownloadManager {
    private(set) var index = OfflineIndex()
    /// The server lets this profile download (the capability and its grant).
    private(set) var usable = false
    /// The smaller copies the server can convert to for this profile (`downloads_converted`);
    /// empty when it offers only originals.
    private(set) var qualities: [DownloadQuality] = []
    /// Why there are no smaller copies, for the Download screen to say.
    private(set) var smaller: SmallerCopies = .unsupported

    enum SmallerCopies: String {
        /// The server offers them (`qualities` lists them).
        case offered
        /// The server knows them but can't make them now (no converter found).
        case unavailable
        /// The server is older than smaller copies, or doesn't say.
        case unsupported
    }
    /// Whose downloads show: the server's address and the profile.
    private(set) var server: String?
    private(set) var profileId: String?
    /// The one being fetched now.
    private(set) var active: String?

    @ObservationIgnored private var api: ArcAPI?
    @ObservationIgnored private var worker: Task<Void, Never>?
    /// Which worker is the current one (a stopped one may still be winding down).
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private let session: URLSession
    @ObservationIgnored private let folder: URL
    /// Told when the server refuses the sign-in, so the app can ask for a new one.
    @ObservationIgnored var signedOut: @MainActor () -> Void = {}

    /// Each request asks for this much; a cut-off connection loses at most one piece.
    private static let piece: Int64 = 16 * 1024 * 1024
    private static let lastKey = "downloads.offline_profile"
    private static let qualityKey = "downloads.quality"

    /// The quality last chosen on the Download screen (nil: Original), kept on this device and
    /// offered first next time, if the server still has it.
    var preferredQuality: String? {
        get {
            let id = UserDefaults.standard.string(forKey: Self.qualityKey)
            return qualities.contains { $0.id == id } ? id : nil
        }
        set { UserDefaults.standard.set(newValue, forKey: Self.qualityKey) }
    }

    init() {
        let config = URLSessionConfiguration.default
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        config.waitsForConnectivity = false
        session = URLSession(configuration: config)
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = support.appendingPathComponent("Downloads", isDirectory: true)
        prepareFolder()
        index = Self.read(folder)
    }

    // MARK: - what the screens read

    /// This profile's downloads, newest first.
    var titles: [OfflineTitle] {
        guard let server, let profileId else { return [] }
        return index.titles(server: server, profileId: profileId).sorted { $0.added > $1.added }
    }

    func title(for itemId: String) -> OfflineTitle? {
        guard let server, let profileId else { return nil }
        return index.title(server: server, profileId: profileId, itemId: itemId)
    }

    func fileURL(_ title: OfflineTitle) -> URL? {
        guard title.phase == .available, let name = title.mediaFile else { return nil }
        let url = folder.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func posterURL(_ title: OfflineTitle) -> URL? {
        title.posterFile.map { folder.appendingPathComponent($0) }
    }

    /// The profile whose downloads can be watched when the server can't be reached: the last
    /// one used here, if it has no PIN (offline, a PIN can't be checked).
    var offlineProfile: (server: String, profileId: String)? {
        guard let saved = UserDefaults.standard.string(forKey: Self.lastKey) else { return nil }
        let parts = saved.split(separator: "\n", maxSplits: 1).map(String.init)
        guard parts.count == 2, !index.titles(server: parts[0], profileId: parts[1]).isEmpty else { return nil }
        return (parts[0], parts[1])
    }

    // MARK: - who's watching

    /// A profile was chosen: show its downloads, ask whether it may download, and carry on with
    /// any left unfinished.
    func attach(api: ArcAPI, server: String, profile: Profile) async {
        stopWorker()
        self.api = api
        self.server = server
        profileId = profile.id
        UserDefaults.standard.set(profile.hasPin ? nil : "\(server)\n\(profile.id)", forKey: Self.lastKey)
        await readCapabilities(api, log: true)
        startWorker()
    }

    /// Asks the server again what it offers (the Download screen, each time it opens), so a
    /// server updated while the app was open is noticed.
    func refreshCapabilities() async {
        guard let api else { return }
        await readCapabilities(api, log: false)
    }

    private func readCapabilities(_ api: ArcAPI, log: Bool) async {
        let caps: Capabilities
        do {
            caps = try await api.capabilities()
        } catch {
            // Keep what was known: a passing failure shouldn't hide Download.
            if log {
                usable = false
                qualities = []
                smaller = .unsupported
            }
            ArcLogApp.debug("downloads: capabilities unavailable (\(type(of: error)))")
            return
        }
        usable = caps.usable("downloads_original")
        let converted = caps.features["downloads_converted"]
        let presets = caps.downloadQualities.filter { !$0.id.isEmpty }
        let was = smaller
        if usable && caps.usable("downloads_converted") && !presets.isEmpty {
            qualities = presets
            smaller = .offered
        } else {
            qualities = []
            smaller = converted?.supported == true ? .unavailable : .unsupported
        }
        if log || was != smaller {
            ArcLogApp.info("downloads: originals \(usable ? "allowed" : "not allowed"), smaller copies \(smaller.rawValue)")
        }
    }

    /// Watching downloads with no connection: the profile's list, nothing fetched.
    func attachOffline(server: String, profileId: String) {
        stopWorker()
        api = nil
        usable = false
        qualities = []
        smaller = .unsupported
        self.server = server
        self.profileId = profileId
    }

    /// Signed out, switched profile or changed server: nothing more is fetched for that profile,
    /// and its downloads stop showing.
    func detach(forget: Bool = false) {
        stopWorker()
        if forget { UserDefaults.standard.removeObject(forKey: Self.lastKey) }
        api = nil
        usable = false
        qualities = []
        smaller = .unsupported
        server = nil
        profileId = nil
    }

    /// Back in the foreground: carry on.
    func resumeWork() { if worker == nil { startWorker() } }

    // MARK: - actions

    /// Downloads `file` of a film or episode: the original, or a copy the server converts to
    /// `quality`.
    func start(_ item: Item, file: MediaFile, quality: String? = nil) {
        guard let server, let profileId, title(for: item.id) == nil else { return }
        let title = OfflineTitle(id: UUID().uuidString.lowercased(), server: server, profileId: profileId, itemId: item.id,
                                 fileId: file.id, title: item.title, kind: item.kind,
                                 quality: qualities.contains { $0.id == quality } ? quality : nil, seriesTitle: item.seriesTitle,
                                 season: item.seasonNumber, episode: item.episodeNumber, year: item.year,
                                 durationMs: file.durationMs > 0 ? file.durationMs : item.durationMs,
                                 // A converted copy's size is known once the server has made it.
                                 size: quality == nil ? file.size ?? 0 : 0)
        index.titles.append(title)
        save()
        ArcLogApp.info("download added (\(item.kind), \(title.quality ?? "original"))")
        startWorker()
    }

    func pause(_ id: String) {
        if active == id { stopWorker() }
        change(id) { $0.phase = .paused }
        startWorker()
    }

    /// Again after a pause or a failure.
    func resume(_ id: String) {
        change(id) {
            $0.phase = $0.downloadId == nil ? .preparing : .queued
            $0.problem = nil
        }
        startWorker()
    }

    /// A converted copy that couldn't be made: download the original in its place. It's a new
    /// download (a new key: the server keeps a key to the quality first asked for).
    func downloadOriginal(_ id: String) {
        guard let old = current(id), old.quality != nil else { return }
        var fresh = OfflineTitle(id: UUID().uuidString.lowercased(), server: old.server, profileId: old.profileId, itemId: old.itemId,
                                 fileId: old.fileId, title: old.title, kind: old.kind, seriesTitle: old.seriesTitle,
                                 season: old.season, episode: old.episode, year: old.year, durationMs: old.durationMs, added: old.added)
        fresh.overview = old.overview
        fresh.positionMs = old.positionMs
        delete(id)
        index.titles.append(fresh)
        save()
        ArcLogApp.info("download changed to the original (\(old.kind))")
        startWorker()
    }

    /// Removes it from this device and lets the server forget its record (never the original).
    func delete(_ id: String) {
        if active == id { stopWorker() }
        guard let title = index.titles.first(where: { $0.id == id }) else { return }
        removeFiles(title)
        index.titles.removeAll { $0.id == id }
        save()
        ArcLogApp.info("download deleted")
        if let downloadId = title.downloadId, let api { Task { try? await api.releaseDownload(downloadId) } }
        startWorker()
    }

    /// Every download of this server's profile (signing out and deleting them too).
    func deleteAll(server: String, profileId: String) {
        stopWorker()
        for title in index.titles(server: server, profileId: profileId) {
            removeFiles(title)
            if let downloadId = title.downloadId, let api { Task { try? await api.releaseDownload(downloadId) } }
        }
        index.titles.removeAll { $0.server == server && $0.profileId == profileId }
        save()
        ArcLogApp.info("downloads deleted for a profile")
    }

    /// Where it was left, on this device.
    func savePosition(_ id: String, seconds: Double) {
        change(id) { $0.positionMs = Int64(max(0, seconds) * 1000) }
    }

    // MARK: - fetching

    private func startWorker() {
        guard worker == nil, api != nil, nextPending != nil else { return }
        generation += 1
        let run = generation
        worker = Task { [weak self] in
            // A little time to finish a piece if the app goes to the background meanwhile.
            let background = UIApplication.shared.beginBackgroundTask(withName: "Arc downloads")
            defer { UIApplication.shared.endBackgroundTask(background) }
            await self?.work(run)
        }
    }

    private func stopWorker() {
        worker?.cancel()
        worker = nil
        active = nil
    }

    private var nextPending: OfflineTitle? {
        guard let server, let profileId else { return nil }
        return index.titles(server: server, profileId: profileId)
            .sorted { $0.added < $1.added }
            .first { $0.phase == .preparing || $0.phase == .queued || $0.phase == .downloading || $0.phase == .verifying }
    }

    private func work(_ run: Int) async {
        defer {
            if generation == run {
                active = nil
                worker = nil
            }
        }
        while !Task.isCancelled, generation == run, let title = nextPending, let api {
            active = title.id
            let carryOn = await fetch(title.id, api)
            if !carryOn { return }
        }
    }

    /// Why a fetch stopped short.
    private enum Stop: Error {
        /// Leave it for later (no connection, or paused).
        case later
        /// It failed for this reason (a key the screen puts in words).
        case failed(String)
        case signedOut
    }

    /// Prepares, fetches and checks one download. False stops the worker (no connection, or
    /// signed out).
    private func fetch(_ id: String, _ api: ArcAPI) async -> Bool {
        var reprepares = 0
        while true {
            do {
                try await prepare(id, api)
                let manifest = try await readManifest(id, api)
                try await transfer(id, manifest, api)
                try await verify(id)
                try finish(id, manifest)
                if let downloadId = current(id)?.downloadId { try? await api.releaseDownload(downloadId) }
                return true
            } catch Stop.later {
                return false
            } catch Stop.signedOut {
                ArcLogApp.info("downloads stopped: the sign-in was refused")
                signedOut()
                return false
            } catch Stop.failed(let reason) where reason == "changed" && reprepares < 2 {
                // The prepared copy changed or went: prepare it afresh.
                reprepares += 1
                await startOver(id, api)
            } catch Stop.failed(let reason) {
                ArcLogApp.warn("download failed: \(reason)")
                change(id) {
                    $0.phase = .failed
                    $0.problem = reason
                }
                return true
            } catch {
                // Paused, deleted or another profile: whoever stopped it has set its state.
                if Task.isCancelled || error is CancellationError { return false }
                ArcLogApp.info("downloads waiting for a connection (\(type(of: error)))")
                change(id) { if $0.phase != .paused { $0.phase = .queued } }
                return false
            }
        }
    }

    private func current(_ id: String) -> OfflineTitle? { index.titles.first { $0.id == id } }

    /// Keeps the conversion's percentage while the server makes the copy (saved only when it
    /// moves); cleared once it's ready.
    private func noteProgress(_ id: String, _ record: DownloadRecord) {
        let percent = record.ready ? nil : record.progressPercent
        guard current(id)?.convertPercent != percent else { return }
        change(id) { $0.convertPercent = percent }
    }

    /// Registers the download with the server (once: the same key answers with the same record)
    /// and waits for it to be prepared.
    private func prepare(_ id: String, _ api: ArcAPI) async throws {
        guard let title = current(id) else { throw Stop.later }
        var record: DownloadRecord
        do {
            if let downloadId = title.downloadId {
                record = try await api.download(downloadId)
            } else {
                do {
                    record = try await api.prepareDownload(itemId: title.itemId, fileId: title.fileId, key: title.id, quality: title.quality)
                } catch let error as APIError where error.status == 503 && title.quality != nil {
                    // Asking for a converted copy when the server can't encode at the moment.
                    throw Stop.failed("conversion_unavailable")
                }
                change(id) { $0.downloadId = record.id }
            }
            var attempt = 0
            noteProgress(id, record)
            while !record.ready {
                if record.failed {
                    try? await api.releaseDownload(record.id)
                    change(id) { $0.downloadId = nil }
                    throw Stop.failed(record.reasonCode.isEmpty ? "prepare_failed" : record.reasonCode)
                }
                try await Task.sleep(for: .seconds(DownloadPolling.delay(attempt: attempt, converting: record.progressPercent != nil)))
                attempt += 1
                record = try await api.download(record.id)
                noteProgress(id, record)
            }
        } catch let error as APIError {
            throw Self.stop(error)
        }
        if current(id)?.phase == .preparing { change(id) { $0.phase = .queued } }
    }

    private func readManifest(_ id: String, _ api: ArcAPI) async throws -> DownloadManifest {
        guard let downloadId = current(id)?.downloadId else { throw Stop.failed("changed") }
        let manifest: DownloadManifest
        do {
            manifest = try await api.downloadManifest(downloadId)
        } catch let error as APIError {
            throw Self.stop(error)
        }
        guard let media = manifest.media, media.size > 0 else { throw Stop.failed("no_media") }
        if let revision = current(id)?.revision, revision != manifest.revision {
            // Another preparation: never add its bytes to the last one's.
            try? FileManager.default.removeItem(at: partURL(id))
            change(id) { $0.received = 0 }
        }
        change(id) { $0.apply(manifest) }
        return manifest
    }

    private func transfer(_ id: String, _ manifest: DownloadManifest, _ api: ArcAPI) async throws {
        guard let media = manifest.media else { throw Stop.failed("no_media") }
        let part = partURL(id)
        var held = (try? FileManager.default.attributesOfItem(atPath: part.path)[.size] as? Int64) ?? 0
        guard downloadFits(needed: media.size - held, free: freeSpace()) else { throw Stop.failed("no_space") }
        change(id) {
            $0.phase = .downloading
            $0.received = held
        }
        await fetchPoster(id, manifest, api)
        var restarts = 0
        var failures = 0
        while held < media.size {
            try Task.checkCancellation()
            guard let request = api.downloadAssetRequest(media, from: held, length: min(Self.piece, media.size - held)) else {
                throw Stop.failed("no_media")
            }
            let (temp, response) = try await session.download(for: request)
            defer { try? FileManager.default.removeItem(at: temp) }
            let http = response as? HTTPURLResponse
            let step = TransferStep.decide(status: http?.statusCode ?? 0, contentRange: http?.value(forHTTPHeaderField: "Content-Range"),
                                           partial: held, expected: media.size, retryAfter: http?.value(forHTTPHeaderField: "Retry-After"))
            switch step {
            case .append:
                try await Self.append(temp, to: part)
            case .replace:
                try? FileManager.default.removeItem(at: part)
                try FileManager.default.moveItem(at: temp, to: part)
            case .complete:
                return
            case .restart:
                restarts += 1
                guard restarts <= 3 else { throw Stop.failed("transfer_failed") }
                try? FileManager.default.removeItem(at: part)
            case .wait(let seconds):
                try await Task.sleep(for: .seconds(seconds))
            case .reprepare:
                throw Stop.failed("changed")
            case .signedOut:
                throw Stop.signedOut
            case .refused:
                throw Stop.failed("not_allowed")
            case .failed:
                failures += 1
                guard failures <= 5 else { throw Stop.failed("transfer_failed") }
                try await Task.sleep(for: .seconds(5))
            }
            held = (try? FileManager.default.attributesOfItem(atPath: part.path)[.size] as? Int64) ?? 0
            change(id) { $0.received = held }
        }
    }

    /// The poster, for the list (no poster is fine).
    private func fetchPoster(_ id: String, _ manifest: DownloadManifest, _ api: ArcAPI) async {
        guard current(id)?.posterFile == nil, let poster = manifest.poster,
              let request = api.downloadAssetRequest(poster, from: 0) else { return }
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty else { return }
        let name = "\(id).poster"
        do {
            try data.write(to: folder.appendingPathComponent(name), options: .atomic)
            change(id) { $0.posterFile = name }
        } catch {
            ArcLogApp.debug("download poster not kept (\(type(of: error)))")
        }
    }

    /// The whole file's size and SHA-256 must be the server's.
    private func verify(_ id: String) async throws {
        guard let title = current(id) else { throw Stop.later }
        change(id) { $0.phase = .verifying }
        let part = partURL(id)
        let size = (try? FileManager.default.attributesOfItem(atPath: part.path)[.size] as? Int64) ?? 0
        guard size == title.size else {
            try? FileManager.default.removeItem(at: part)
            throw Stop.failed("changed")
        }
        let digest = try await Self.sha256(part)
        try Task.checkCancellation()
        guard let expected = title.sha256, !expected.isEmpty, digest == expected else {
            try? FileManager.default.removeItem(at: part)
            change(id) { $0.received = 0 }
            throw Stop.failed("changed")
        }
    }

    private func finish(_ id: String, _ manifest: DownloadManifest) throws {
        let name = "\(id).\(Self.fileExtension(manifest))"
        let final = folder.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: final)
        try FileManager.default.moveItem(at: partURL(id), to: final)
        change(id) {
            $0.phase = .available
            $0.mediaFile = name
            $0.received = $0.size
            $0.problem = nil
        }
        ArcLogApp.info("download complete")
    }

    /// Releases the old record and prepares a new one.
    private func startOver(_ id: String, _ api: ArcAPI) async {
        if let downloadId = current(id)?.downloadId { try? await api.releaseDownload(downloadId) }
        try? FileManager.default.removeItem(at: partURL(id))
        change(id) {
            $0.downloadId = nil
            $0.revision = nil
            $0.convertPercent = nil
            $0.received = 0
            $0.phase = .preparing
        }
    }

    private static func stop(_ error: APIError) -> Stop {
        switch error.status {
        case 401: return .signedOut
        case 403: return .failed("not_allowed")
        case 404, 409: return .failed("changed")
        case 422: return .failed("unsupported")
        case 429, 503: return .later
        default: return error.status >= 500 ? .later : .failed("prepare_failed")
        }
    }

    // MARK: - files

    private func partURL(_ id: String) -> URL { folder.appendingPathComponent("\(id).part") }

    private func removeFiles(_ title: OfflineTitle) {
        for name in [title.mediaFile, title.posterFile, "\(title.id).part"].compactMap({ $0 }) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    private func freeSpace() -> Int64 {
        let values = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage ?? 0
    }

    private static func fileExtension(_ manifest: DownloadManifest) -> String {
        let container = (manifest.item.container ?? "").lowercased()
        let type = manifest.media?.mediaType.lowercased() ?? ""
        if container.contains("matroska") || container.contains("webm") || type.contains("matroska") { return "mkv" }
        if container.contains("mp4") || container.contains("mov") || type.contains("mp4") { return "mp4" }
        if type.contains("quicktime") { return "mov" }
        if container.contains("mpegts") || type.contains("mp2t") { return "ts" }
        if container.contains("avi") { return "avi" }
        return "mkv"
    }

    private func change(_ id: String, _ edit: (inout OfflineTitle) -> Void) {
        index.update(id, edit)
        save()
    }

    private func prepareFolder() {
        var url = folder
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(index)
            try data.write(to: folder.appendingPathComponent("index.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            ArcLogApp.warn("the downloads list couldn't be saved (\(type(of: error)))")
        }
    }

    private static func read(_ folder: URL) -> OfflineIndex {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("index.json")) else { return OfflineIndex() }
        return (try? JSONDecoder().decode(OfflineIndex.self, from: data)) ?? OfflineIndex()
    }

    /// Adds a piece to the partial file, off the main thread.
    private nonisolated static func append(_ piece: URL, to part: URL) async throws {
        try await Task.detached(priority: .utility) {
            if !FileManager.default.fileExists(atPath: part.path) {
                FileManager.default.createFile(atPath: part.path, contents: nil)
            }
            let out = try FileHandle(forWritingTo: part)
            defer { try? out.close() }
            try out.seekToEnd()
            let input = try FileHandle(forReadingFrom: piece)
            defer { try? input.close() }
            while let chunk = try input.read(upToCount: 1 << 20), !chunk.isEmpty {
                try out.write(contentsOf: chunk)
            }
        }.value
    }

    private nonisolated static func sha256(_ file: URL) async throws -> String {
        try await Task.detached(priority: .utility) {
            let input = try FileHandle(forReadingFrom: file)
            defer { try? input.close() }
            var hasher = SHA256()
            while let chunk = try input.read(upToCount: 4 << 20), !chunk.isEmpty {
                try Task.checkCancellation()
                hasher.update(data: chunk)
            }
            return hasher.finalize().map { String(format: "%02x", $0) }.joined()
        }.value
    }
}
