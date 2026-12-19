import XCTest
@testable import WatchlistPlayer_iOS

final class PlaybackHTTPOriginTests: XCTestCase {
    func testDefaultHTTPSPortMatchesImplicitPort() throws {
        let origin = try XCTUnwrap(PlaybackHTTPOrigin(url: XCTUnwrap(URL(string: "https://media.example/video.m3u8"))))
        let explicitDefaultPort = try XCTUnwrap(URL(string: "https://media.example:443/segment.ts"))

        XCTAssertTrue(origin.matches(explicitDefaultPort))
    }

    func testDefaultHTTPPortMatchesImplicitPort() throws {
        let origin = try XCTUnwrap(PlaybackHTTPOrigin(url: XCTUnwrap(URL(string: "http://media.example/video.m3u8"))))
        let explicitDefaultPort = try XCTUnwrap(URL(string: "http://media.example:80/segment.ts"))

        XCTAssertTrue(origin.matches(explicitDefaultPort))
    }

    func testDifferentHostIsRejected() throws {
        let origin = try XCTUnwrap(PlaybackHTTPOrigin(url: XCTUnwrap(URL(string: "https://media.example/video.m3u8"))))
        let redirectedURL = try XCTUnwrap(URL(string: "https://cdn.example/segment.ts"))

        XCTAssertFalse(origin.matches(redirectedURL))
    }

    func testDifferentPortIsRejected() throws {
        let origin = try XCTUnwrap(PlaybackHTTPOrigin(url: XCTUnwrap(URL(string: "https://media.example:8443/video.m3u8"))))
        let redirectedURL = try XCTUnwrap(URL(string: "https://media.example:9443/segment.ts"))

        XCTAssertFalse(origin.matches(redirectedURL))
    }

    func testHTTPSOriginRejectsHTTPDowngrade() throws {
        let origin = try XCTUnwrap(PlaybackHTTPOrigin(url: XCTUnwrap(URL(string: "https://media.example/video.m3u8"))))
        let downgradedURL = try XCTUnwrap(URL(string: "http://media.example/video.m3u8"))

        XCTAssertFalse(origin.matches(downgradedURL))
    }

    func testHostnameComparisonIsCaseInsensitive() throws {
        let origin = try XCTUnwrap(PlaybackHTTPOrigin(url: XCTUnwrap(URL(string: "https://MEDIA.EXAMPLE/video.m3u8"))))
        let candidate = try XCTUnwrap(URL(string: "https://media.example/segment.ts"))

        XCTAssertTrue(origin.matches(candidate))
    }

    func testUnsupportedSchemesAreRejected() {
        XCTAssertNil(PlaybackHTTPOrigin(url: URL(string: "file:///tmp/video.m3u8")!))
    }

    func testInvalidPortsAreRejected() {
        XCTAssertNil(PlaybackHTTPOrigin(url: URL(string: "https://media.example:0/video.m3u8")!))
        XCTAssertNil(PlaybackHTTPOrigin(url: URL(string: "https://media.example:65536/video.m3u8")!))
    }
}
