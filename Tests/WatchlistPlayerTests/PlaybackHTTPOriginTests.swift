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


final class PlaybackSourceResolverTests: XCTestCase {
    func testTrimsWhitespaceAroundSourceAddress() throws {
        let resolved = try PlaybackSourceResolver.resolve(
            itemID: "item-1",
            source: makeSource(path: "  /Videos/item-1/stream.m3u8  "),
            playSessionID: "session-1",
            serverURL: "https://media.example"
        )

        XCTAssertEqual(resolved.url.absoluteString, "https://media.example/Videos/item-1/stream.m3u8")
    }

    func testRequiredHeadersAreAvailableOnlyToOriginalOrigin() throws {
        let resolved = try PlaybackSourceResolver.resolve(
            itemID: "item-1",
            source: makeSource(
                path: "https://media.example/video.m3u8",
                headers: ["X-Stream-Token": "test-token"]
            ),
            playSessionID: nil,
            serverURL: "https://media.example"
        )

        XCTAssertEqual(
            resolved.headers(for: URL(string: "https://media.example/segment.ts")!),
            ["X-Stream-Token": "test-token"]
        )
        XCTAssertEqual(
            resolved.headers(for: URL(string: "https://media.example:443/segment.ts")!),
            ["X-Stream-Token": "test-token"]
        )
        XCTAssertTrue(resolved.headers(for: URL(string: "https://cdn.example/segment.ts")!).isEmpty)
        XCTAssertTrue(resolved.headers(for: URL(string: "http://media.example/segment.ts")!).isEmpty)
    }

    func testRejectsTransportManagedHeader() {
        let source = makeSource(path: "/video.m3u8", headers: ["Host": "attacker.example"])

        XCTAssertThrowsError(
            try PlaybackSourceResolver.resolve(
                itemID: "item-1",
                source: source,
                playSessionID: nil,
                serverURL: "https://media.example"
            )
        )
    }

    func testRejectsHeaderValueContainingLineBreak() {
        let source = makeSource(path: "/video.m3u8", headers: ["X-Stream-Token": "safe\r\nX-Injected: yes"])

        XCTAssertThrowsError(
            try PlaybackSourceResolver.resolve(
                itemID: "item-1",
                source: source,
                playSessionID: nil,
                serverURL: "https://media.example"
            )
        )
    }

    func testRejectsDuplicateHeaderNamesIgnoringCase() {
        let source = makeSource(
            path: "/video.m3u8",
            headers: ["X-Stream-Token": "one", "x-stream-token": "two"]
        )

        XCTAssertThrowsError(
            try PlaybackSourceResolver.resolve(
                itemID: "item-1",
                source: source,
                playSessionID: nil,
                serverURL: "https://media.example"
            )
        )
    }

    func testRejectsInvalidServerURL() {
        let source = makeSource(path: "/video.m3u8")

        XCTAssertThrowsError(
            try PlaybackSourceResolver.resolve(
                itemID: "item-1",
                source: source,
                playSessionID: nil,
                serverURL: "file:///media"
            )
        )
    }

    func testUsesTranscodingURLOnlyWhenDirectPlayIsUnavailable() throws {
        let source = JellyfinMediaSource(
            id: "source-1",
            name: nil,
            path: "/original/video.mkv",
            container: "mkv",
            size: nil,
            runTimeTicks: nil,
            mediaStreams: nil,
            requiredHTTPHeaders: nil,
            protocolName: "http",
            supportsDirectPlay: false,
            supportsDirectStream: true,
            supportsTranscoding: true,
            transcodingURL: "https://transcode.example/session/master.m3u8",
            transcodingContainer: "m3u8",
            aiostreams: nil
        )

        let resolved = try PlaybackSourceResolver.resolve(
            itemID: "item-1",
            source: source,
            playSessionID: nil,
            serverURL: "https://media.example"
        )

        XCTAssertTrue(resolved.usesTranscodingURL)
        XCTAssertEqual(resolved.url.absoluteString, "https://transcode.example/session/master.m3u8")
        XCTAssertEqual(resolved.container, "m3u8")
    }

    func testDirectPlayKeepsOriginalSourcePathWhenTranscodingURLExists() throws {
        let source = JellyfinMediaSource(
            id: "source-1",
            name: nil,
            path: "/original/video.mkv",
            container: "mkv",
            size: nil,
            runTimeTicks: nil,
            mediaStreams: nil,
            requiredHTTPHeaders: nil,
            protocolName: "file",
            supportsDirectPlay: true,
            supportsDirectStream: true,
            supportsTranscoding: true,
            transcodingURL: "https://transcode.example/session/master.m3u8",
            transcodingContainer: "m3u8",
            aiostreams: nil
        )

        let resolved = try PlaybackSourceResolver.resolve(
            itemID: "item-1",
            source: source,
            playSessionID: nil,
            serverURL: "https://media.example"
        )

        XCTAssertFalse(resolved.usesTranscodingURL)
        XCTAssertEqual(resolved.url.absoluteString, "https://media.example/original/video.mkv")
        XCTAssertEqual(resolved.container, "mkv")
    }

    func testRejectsServerURLContainingCredentials() {
        let source = makeSource(path: "/video.m3u8")

        XCTAssertThrowsError(
            try PlaybackSourceResolver.resolve(
                itemID: "item-1",
                source: source,
                playSessionID: nil,
                serverURL: "https://user:password@media.example"
            )
        )
    }

    func testRejectsServerURLContainingFragment() {
        let source = makeSource(path: "/video.m3u8")

        XCTAssertThrowsError(
            try PlaybackSourceResolver.resolve(
                itemID: "item-1",
                source: source,
                playSessionID: nil,
                serverURL: "https://media.example/#fragment"
            )
        )
    }

    func testBlankTranscodingURLFallsBackToOriginalSourcePath() throws {
        let source = JellyfinMediaSource(
            id: "source-1",
            name: nil,
            path: "/original/video.mkv",
            container: "mkv",
            size: nil,
            runTimeTicks: nil,
            mediaStreams: nil,
            requiredHTTPHeaders: nil,
            protocolName: "http",
            supportsDirectPlay: false,
            supportsDirectStream: true,
            supportsTranscoding: true,
            transcodingURL: "  ",
            transcodingContainer: "m3u8",
            aiostreams: nil
        )

        let resolved = try PlaybackSourceResolver.resolve(
            itemID: "item-1",
            source: source,
            playSessionID: nil,
            serverURL: "https://media.example"
        )

        XCTAssertFalse(resolved.usesTranscodingURL)
        XCTAssertEqual(resolved.url.absoluteString, "https://media.example/original/video.mkv")
        XCTAssertEqual(resolved.container, "mkv")
    }

    func testRejectsMissingSourceAddress() {
        let source = makeSource(path: nil)

        XCTAssertThrowsError(
            try PlaybackSourceResolver.resolve(
                itemID: "item-1",
                source: source,
                playSessionID: nil,
                serverURL: "https://media.example"
            )
        )
    }

    private func makeSource(
        path: String?,
        headers: [String: String]? = nil
    ) -> JellyfinMediaSource {
        JellyfinMediaSource(
            id: "source-1",
            name: nil,
            path: path,
            container: "m3u8",
            size: nil,
            runTimeTicks: nil,
            mediaStreams: nil,
            requiredHTTPHeaders: headers,
            protocolName: "hls",
            supportsDirectPlay: true,
            supportsDirectStream: true,
            supportsTranscoding: false,
            transcodingURL: nil,
            transcodingContainer: nil,
            aiostreams: nil
        )
    }
}
