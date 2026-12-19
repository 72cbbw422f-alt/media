import XCTest
@testable import WatchlistPlayer_iOS

@MainActor
final class PlaybackCoordinatorTests: XCTestCase {
    func testStartReportsPlaybackAndStopReportsFinalPositionInOrder() async throws {
        var events: [String] = []
        let coordinator = makeCoordinator(events: &events)
        let engine = FakePlaybackEngine()
        let (item, source, resolved) = try makeFixture()

        await coordinator.start(item: item, source: source, resolvedSource: resolved, using: engine)

        XCTAssertTrue(coordinator.isActive)
        XCTAssertEqual(coordinator.snapshot.status, .playing)
        XCTAssertEqual(events, ["started"])

        engine.currentSnapshot.position = 42
        await coordinator.stop()

        XCTAssertFalse(coordinator.isActive)
        XCTAssertEqual(events, ["started", "progress:42.0", "stopped:42.0"])
        XCTAssertEqual(engine.stopCallCount, 1)
    }

    func testPrepareFailureStopsEngineAndReportsFailedStop() async throws {
        var events: [String] = []
        let coordinator = makeCoordinator(events: &events)
        let engine = FakePlaybackEngine()
        engine.prepareError = PlaybackEngineError.engineFailed("prepare failed")
        let (item, source, resolved) = try makeFixture()

        await coordinator.start(item: item, source: source, resolvedSource: resolved, using: engine)

        XCTAssertFalse(coordinator.isActive)
        XCTAssertEqual(engine.stopCallCount, 1)
        XCTAssertEqual(events, ["stopped:0.0:failed"])
        XCTAssertNotNil(coordinator.lastError)
    }

    func testRepeatedStopDoesNotStopOrReportTheSameSessionTwice() async throws {
        var events: [String] = []
        let coordinator = makeCoordinator(events: &events)
        let engine = FakePlaybackEngine()
        let (item, source, resolved) = try makeFixture()

        await coordinator.start(item: item, source: source, resolvedSource: resolved, using: engine)
        await coordinator.stop()
        await coordinator.stop()

        XCTAssertEqual(engine.stopCallCount, 1)
        XCTAssertEqual(events.filter { $0 == "started" }.count, 1)
        XCTAssertEqual(events.filter { $0 == "stopped:0.0" }.count, 1)
    }

    private func makeCoordinator(events: inout [String]) -> PlaybackCoordinator {
        // The callbacks are synchronous on the main actor apart from their
        // async contract, so capture the test-owned event log by reference.
        let log = EventLog()
        events = log.values
        return PlaybackCoordinator(
            reportStarted: { _, _, _, _, _ in log.values.append("started") },
            reportProgress: { _, _, position, _, _, _, _, _ in
                log.values.append("progress:\(position)")
            },
            reportStopped: { _, _, position, failed, _ in
                log.values.append(failed ? "stopped:\(position):failed" : "stopped:\(position)")
            }
        )
    }

    private func makeFixture() throws -> (JellyfinMediaItem, JellyfinMediaSource, ResolvedPlaybackSource) {
        let itemData = Data(#"{"Id":"item-1","Name":"Test movie"}"#.utf8)
        let item = try JSONDecoder().decode(JellyfinMediaItem.self, from: itemData)
        let source = JellyfinMediaSource(
            id: "source-1",
            name: "Test source",
            path: "/video.mp4",
            container: "mp4",
            size: nil,
            runTimeTicks: nil,
            mediaStreams: nil,
            requiredHTTPHeaders: nil,
            protocolName: "http",
            supportsDirectPlay: true,
            supportsDirectStream: false,
            supportsTranscoding: false,
            transcodingURL: nil,
            transcodingContainer: nil,
            aiostreams: nil
        )
        let url = try XCTUnwrap(URL(string: "https://media.example/video.mp4"))
        let origin = try XCTUnwrap(PlaybackHTTPOrigin(url: url))
        let resolved = ResolvedPlaybackSource(
            itemID: item.id,
            mediaSourceID: source.id,
            playSessionID: "play-session-1",
            url: url,
            requiredHTTPHeaders: [:],
            httpHeaderOrigin: origin,
            protocolName: "http",
            container: "mp4",
            usesTranscodingURL: false,
            supportsDirectPlay: true,
            supportsDirectStream: false,
            supportsTranscoding: false
        )
        return (item, source, resolved)
    }
}

@MainActor
private final class FakePlaybackEngine: PlaybackEngine {
    var currentSnapshot = PlaybackEngineSnapshot(status: .idle)
    var snapshot: PlaybackEngineSnapshot { currentSnapshot }
    var prepareError: Error?
    private(set) var stopCallCount = 0

    func prepare(_ source: ResolvedPlaybackSource) async throws {
        if let prepareError { throw prepareError }
        currentSnapshot = PlaybackEngineSnapshot(
            status: .ready,
            position: 0,
            duration: 120,
            isSeekingAvailable: true
        )
    }

    func play() {
        currentSnapshot.status = .playing
    }

    func pause() {
        currentSnapshot.status = .paused
    }

    func seek(to position: TimeInterval) async throws {
        currentSnapshot.position = position
    }

    func selectAudioTrack(index: Int?) async throws {
        currentSnapshot.selectedAudioStreamIndex = index
    }

    func selectSubtitleTrack(index: Int?) async throws {
        currentSnapshot.selectedSubtitleStreamIndex = index
    }

    func loadExternalSubtitle(_ subtitle: ExternalSubtitleAsset) async throws {}
    func disableExternalSubtitles() async throws {}

    func stop() async {
        stopCallCount += 1
        currentSnapshot.status = .idle
    }
}

@MainActor
private final class EventLog {
    var values: [String] = []
}
