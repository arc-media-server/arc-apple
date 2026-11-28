import XCTest
@testable import ArcKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class DownloadsTests: XCTestCase {
    private var api: ArcAPI!

    override func setUp() {
        StubArc.answers = []
        StubArc.requests = []
        StubArc.bodies = []
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubArc.self]
        api = ArcAPI(baseURL: URL(string: "http://arc.test:8099/")!, session: URLSession(configuration: config), token: { "t0k" })
    }

    private func answer(_ status: Int, _ body: String = "{}") { StubArc.answers.append(.init(status: status, body: body)) }

    func testPreparingSendsTheFileAndKey() async throws {
        answer(201, #"{"id":"d1","item_id":"m1","file_id":7,"state":"preparing","revision":"r1","size":0,"created_at":5}"#)
        let record = try await api.prepareDownload(itemId: "m1", fileId: 7, key: "k-1")
        XCTAssertEqual(record.id, "d1")
        XCTAssertEqual(record.state, "preparing")
        XCTAssertFalse(record.ready)
        XCTAssertEqual(StubArc.requests[0].httpMethod, "POST")
        XCTAssertEqual(StubArc.requests[0].url?.path, "/api/v1/downloads")
        XCTAssertEqual(StubArc.bodies[0], #"{"file_id":7,"idempotency_key":"k-1","item_id":"m1","mode":"original"}"#)
    }

    func testAReadyRecordAndItsManifest() async throws {
        answer(200, #"{"id":"d1","state":"ready","sha256":"ABC","size":1000}"#)
        answer(200, """
        {"download_id":"d1","revision":"r1","server_id":"s","profile_id":"p","mode":"original",
         "item":{"id":"e1","kind":"episode","title":"Pilot","series_title":"Show","season":1,"episode":4,"duration_ms":60000},
         "assets":[{"id":"a1","role":"media","url":"/api/v1/downloads/d1/assets/a1","media_type":"video/x-matroska","size":1000,"sha256":"ABC"},
                   {"id":"a2","role":"poster","url":"/api/v1/downloads/d1/assets/a2","media_type":"image/jpeg","size":10,"sha256":"x"}],
         "unavailable":[{"role":"subtitle","reason_code":"unsupported_format","language":"en"}]}
        """)
        let record = try await api.download("d1")
        XCTAssertTrue(record.ready)
        let manifest = try await api.downloadManifest("d1")
        XCTAssertEqual(manifest.media?.id, "a1")
        XCTAssertEqual(manifest.poster?.id, "a2")
        XCTAssertEqual(manifest.unavailable.first?.reasonCode, "unsupported_format")
        XCTAssertEqual(StubArc.requests[1].url?.path, "/api/v1/downloads/d1/manifest")

        var title = OfflineTitle(id: "x", server: "http://arc.test", profileId: "p", itemId: "e1", fileId: 7, title: "", kind: "episode")
        title.apply(manifest)
        XCTAssertEqual(title.title, "Pilot")
        XCTAssertEqual(title.seriesTitle, "Show")
        XCTAssertEqual(title.episode, 4)
        XCTAssertEqual(title.size, 1000)
        XCTAssertEqual(title.sha256, "abc")
        XCTAssertEqual(title.revision, "r1")
    }

    func testReleasingAnUnknownRecordIsFine() async throws {
        answer(404, #"{"error":"not found"}"#)
        try await api.releaseDownload("gone")
        XCTAssertEqual(StubArc.requests[0].httpMethod, "DELETE")
        answer(500)
        do {
            try await api.releaseDownload("d1")
            XCTFail("a server error should throw")
        } catch let error as APIError {
            XCTAssertEqual(error.status, 500)
        }
    }

    func testAssetRequestsCarryTheSignInAndRange() throws {
        let asset = try ArcJSON.decoder.decode(DownloadManifest.Asset.self, from: Data(#"{"id":"a1","url":"/api/v1/downloads/d1/assets/a1"}"#.utf8))
        let fresh = try XCTUnwrap(api.downloadAssetRequest(asset, from: 0))
        XCTAssertEqual(fresh.url?.absoluteString, "http://arc.test:8099/api/v1/downloads/d1/assets/a1")
        XCTAssertEqual(fresh.value(forHTTPHeaderField: "Authorization"), "Bearer t0k")
        XCTAssertNil(fresh.value(forHTTPHeaderField: "Range"))
        let resumed = try XCTUnwrap(api.downloadAssetRequest(asset, from: 500, length: 100))
        XCTAssertEqual(resumed.value(forHTTPHeaderField: "Range"), "bytes=500-599")
        let open = try XCTUnwrap(api.downloadAssetRequest(asset, from: 500))
        XCTAssertEqual(open.value(forHTTPHeaderField: "Range"), "bytes=500-")
        XCTAssertEqual(api.assetURL("downloads/d1/assets/a1")?.absoluteString, "http://arc.test:8099/api/v1/downloads/d1/assets/a1")
        // Never another host: the token goes only to this server.
        XCTAssertNil(api.assetURL("https://elsewhere.test/a"))
    }

    func testContentRange() {
        XCTAssertEqual(ContentRange("bytes 100-199/1000"), ContentRange("bytes 100-199/1000"))
        let r = ContentRange("bytes 100-199/1000")
        XCTAssertEqual(r?.start, 100)
        XCTAssertEqual(r?.end, 199)
        XCTAssertEqual(r?.total, 1000)
        let star = ContentRange("bytes */1000")
        XCTAssertNil(star?.start)
        XCTAssertEqual(star?.total, 1000)
        XCTAssertNil(ContentRange("items 1-2/3"))
        XCTAssertNil(ContentRange("bytes 9-1/3"))
        XCTAssertNil(ContentRange(nil))
    }

    func testWhatEachRangeAnswerMeans() {
        func step(_ status: Int, _ range: String? = nil, partial: Int64 = 100, retry: String? = nil) -> TransferStep {
            TransferStep.decide(status: status, contentRange: range, partial: partial, expected: 1000, retryAfter: retry)
        }
        XCTAssertEqual(step(206, "bytes 100-199/1000"), .append)
        XCTAssertEqual(step(206, "bytes 0-99/1000"), .restart)
        XCTAssertEqual(step(206, nil), .restart)
        XCTAssertEqual(step(206, "bytes 100-199/2000"), .reprepare)
        XCTAssertEqual(step(200), .replace)
        XCTAssertEqual(step(416, "bytes */1000", partial: 1000), .complete)
        XCTAssertEqual(step(416, "bytes */1000", partial: 1200), .restart)
        XCTAssertEqual(step(416, "bytes */900", partial: 900), .reprepare)
        XCTAssertEqual(step(429, retry: "3"), .wait(3))
        XCTAssertEqual(step(503), .wait(3))
        XCTAssertEqual(step(429, retry: "600"), .wait(60))
        XCTAssertEqual(step(409), .reprepare)
        XCTAssertEqual(step(401), .signedOut)
        XCTAssertEqual(step(403), .refused)
        XCTAssertEqual(step(404), .refused)
        XCTAssertEqual(step(500), .failed)
    }

    func testPollingSlowsDown() {
        XCTAssertEqual(DownloadPolling.delay(attempt: 0), 1)
        XCTAssertLessThan(DownloadPolling.delay(attempt: 2), DownloadPolling.delay(attempt: 5))
        XCTAssertEqual(DownloadPolling.delay(attempt: 50), 30)
    }

    func testTheIndexKeepsEachProfilesOwn() throws {
        var a = OfflineTitle(id: "1", server: "s1", profileId: "p1", itemId: "m1", fileId: 1, title: "Heat", kind: "movie", size: 1000)
        a.phase = .available
        let b = OfflineTitle(id: "2", server: "s1", profileId: "p2", itemId: "m2", fileId: 2, title: "Ran", kind: "movie")
        var index = OfflineIndex(titles: [a, b])
        XCTAssertEqual(index.titles(server: "s1", profileId: "p1").map(\.id), ["1"])
        XCTAssertEqual(index.titles(server: "s2", profileId: "p1"), [])
        XCTAssertEqual(index.title(server: "s1", profileId: "p2", itemId: "m2")?.id, "2")
        XCTAssertEqual(index.next?.id, "2")
        index.update("1") { $0.received = 250 }
        XCTAssertEqual(index.titles[0].fraction, 0.25)
        // Survives being saved and read back.
        let data = try JSONEncoder().encode(index)
        XCTAssertEqual(try JSONDecoder().decode(OfflineIndex.self, from: data), index)
    }

    func testFreeSpace() {
        XCTAssertTrue(downloadFits(needed: 1_000_000_000, free: 10_000_000_000))
        XCTAssertFalse(downloadFits(needed: 9_500_000_000, free: 10_000_000_000))
        XCTAssertFalse(downloadFits(needed: 0, free: 10_000_000_000))
        XCTAssertFalse(downloadFits(needed: 100_000_000, free: 250_000_000))
    }

    func testAConvertedCopySendsItsQuality() async throws {
        answer(201, #"{"id":"d2","item_id":"m1","file_id":7,"state":"preparing","mode":"converted","quality":"720p","size":0}"#)
        let record = try await api.prepareDownload(itemId: "m1", fileId: 7, key: "k-2", quality: "720p")
        XCTAssertEqual(record.mode, "converted")
        XCTAssertEqual(record.quality, "720p")
        XCTAssertEqual(StubArc.bodies[0], #"{"file_id":7,"idempotency_key":"k-2","item_id":"m1","mode":"converted","quality":"720p"}"#)
    }

    func testCapabilitiesListTheQualities() throws {
        let caps = try ArcJSON.decoder.decode(Capabilities.self, from: Data("""
        {"features":{"downloads_original":{"supported":true,"available":true,"allowed":true},
                     "downloads_converted":{"supported":true,"available":true,"allowed":true}},
         "download_qualities":[{"id":"720p","max_height":720,"video_kbps":4000},{"id":"1080p","max_height":1080,"video_kbps":8000},
                               {"id":"480p","max_height":480,"video_kbps":1500}]}
        """.utf8))
        XCTAssertTrue(caps.usable("downloads_converted"))
        XCTAssertEqual(caps.downloadQualities.map(\.id), ["720p", "1080p", "480p"])
        // An older server: no list.
        XCTAssertEqual(try ArcJSON.decoder.decode(Capabilities.self, from: Data(#"{"features":{}}"#.utf8)).downloadQualities, [])

        let all = caps.downloadQualities
        XCTAssertEqual(DownloadQuality.offered(all, sourceHeight: nil).map(\.id), ["1080p", "720p", "480p"])
        XCTAssertEqual(DownloadQuality.offered(all, sourceHeight: 2160).map(\.id), ["1080p", "720p", "480p"])
        XCTAssertEqual(DownloadQuality.offered(all, sourceHeight: 1080).map(\.id), ["1080p", "720p", "480p"])
        XCTAssertEqual(DownloadQuality.offered(all, sourceHeight: 720).map(\.id), ["720p", "480p"])
        XCTAssertEqual(DownloadQuality.offered(all, sourceHeight: 360).map(\.id), ["480p"])

        // Two hours at 720p: (4000 + 160) kbps × 7200 s ≈ 3.7 GB.
        XCTAssertEqual(all[0].estimatedBytes(durationMs: 7_200_000), 3_744_000_000)
        XCTAssertEqual(all[0].estimatedBytes(durationMs: 0), 0)
    }

    func testAnOlderIndexStillReads() throws {
        // Saved before quality existed: it reads as the original.
        let old = #"{"titles":[{"id":"1","server":"s","profileId":"p","itemId":"m","fileId":1,"title":"Heat","kind":"movie","durationMs":0,"size":0,"phase":"available","received":0,"positionMs":0,"added":0}]}"#
        let index = try JSONDecoder().decode(OfflineIndex.self, from: Data(old.utf8))
        XCTAssertNil(index.titles[0].quality)
    }

    func testConversionProgress() async throws {
        answer(200, #"{"id":"d2","state":"preparing","mode":"converted","quality":"720p","progress_percent":42}"#)
        answer(200, #"{"id":"d3","state":"preparing"}"#)
        let converting = try await api.download("d2")
        XCTAssertEqual(converting.progressPercent, 42)
        // An original, queued work or an older server: no percentage.
        let original = try await api.download("d3")
        XCTAssertNil(original.progressPercent)

        XCTAssertEqual(DownloadPolling.delay(attempt: 50, converting: true), 5)
        XCTAssertEqual(DownloadPolling.delay(attempt: 0, converting: true), 1)
        XCTAssertEqual(DownloadPolling.delay(attempt: 50, converting: false), 30)

        var title = OfflineTitle(id: "1", server: "s", profileId: "p", itemId: "m", fileId: 1, title: "Heat", kind: "movie", quality: "720p")
        XCTAssertNil(title.convertFraction)
        title.convertPercent = 42
        XCTAssertEqual(title.convertFraction, 0.42)
        title.phase = .downloading
        XCTAssertNil(title.convertFraction)
    }

    /// The answer of a server with converted downloads (arc-media-server main, 28 November), as
    /// its own test printed it.
    func testARealServersCapabilities() throws {
        let raw = #"{"api_version":1,"features":{"browse":{"supported":true,"available":true,"allowed":true},"downloads_converted":{"supported":true,"available":true,"allowed":true},"downloads_original":{"supported":true,"available":true,"allowed":true},"downloads_preparation":{"supported":true,"available":true,"allowed":true},"transcoding":{"supported":true,"available":false,"allowed":true}},"download_qualities":[{"id":"1080p","max_height":1080,"video_kbps":8000},{"id":"720p","max_height":720,"video_kbps":4000},{"id":"480p","max_height":480,"video_kbps":1500}]}"#
        let caps = try ArcJSON.decoder.decode(Capabilities.self, from: Data(raw.utf8))
        XCTAssertTrue(caps.usable("downloads_original"))
        XCTAssertTrue(caps.usable("downloads_converted"))
        XCTAssertEqual(caps.downloadQualities.map(\.id), ["1080p", "720p", "480p"])
    }
}
