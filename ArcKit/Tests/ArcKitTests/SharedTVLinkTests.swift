#if canImport(CryptoKit)
import Foundation
import XCTest
@testable import ArcKit

final class SharedTVLinkTests: XCTestCase {
    func testPairingVectorAndSignatureMessage() {
        let hex = "046b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296" +
            "4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5"
        let bytes = Array(hex)
        let key = Data(stride(from: 0, to: bytes.count, by: 2).map {
            UInt8(String(bytes[$0...$0+1]), radix: 16)!
        })
        XCTAssertEqual(SharedTVLink.verification(key), "B8381D2EF6CE")
        XCTAssertEqual(SharedTVLink.numericCode(key), "47296462")
        XCTAssertEqual(SharedTVLink.claimMessage("https://arc.example", "request", "offer", "challenge"),
            Data("arc-device-claim-v1\nhttps://arc.example\nrequest\noffer\nchallenge".utf8))
    }

    func testOfferedOriginMustBeCanonicalHTTPS() {
        XCTAssertNotNil(SharedTVLink.serverOrigin("https://arc.example:8443"))
        for value in ["https://arc.example/", "https://ARC.example", "http://arc.example",
                      "https://arc.example:443", "https://user@arc.example", "https://127.0.0.1",
                      "https://arc.example?x=y", "https://arc.example/path"] {
            XCTAssertNil(SharedTVLink.serverOrigin(value), value)
        }
    }
}
#endif
