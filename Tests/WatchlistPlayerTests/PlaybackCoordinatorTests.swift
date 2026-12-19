import XCTest
@testable import WatchlistPlayer_iOS

@MainActor
final class PlaybackCoordinatorTests: XCTestCase {
    func testStartReportsPlaybackAndStopReportsFinalPositionInOrder() async throws {
        let log = EventLog()
        let coordinator = makeCoordinator(log: log)
        let engine = FakePlaybackEngine()
        let (item, source, resolved) = try makeFixture()

        await coordinator.start(item: item, source: source, resolvedSource: resolved, using: engine)

        XCTAssertTrue(coordinator.isActive)
        XCTAssertEqual(coordinator.snapshot.status, .playing)
        XCTAssertEqual(log.values, ["started"])

        engine.currentSnapshot.position = 42
        await coordinator.stop()

        XCTAssertFalse(coordinator.isActive)
        XCTAssertEqual(log.values, ["started", "progress:42.0", "stopped:42.0"])
        XCTAssertEqual(engine.stopCallCount, 1)
    }

    func testPrepareFailureStopsEngineAndReportsFailedStop() async throws {
        let log = EventLog()
        let coordinator = makeCoordinator(log: log)
        let engine = FakePlaybackEngine()
        engine.prepareError = PlaybackEngineError.engineFailed("prepare failed")
        let (item, source, resolved) = try makeFixture()

        await coordinator.start(item: item, source: source, resolvedSource: resolved, using: engine)

        XCTAssertFalse(coordinator.isActive)
        XCTAssertEqual(engine.stopCallCount, 1)
        XCTAssertEqual(log.values, ["stopped:0.0:failed"])
        XCTAssertNotNil(coordinator.lastError)
    }

    func testRepeatedStopDoesNotStopOrReportTheSameSessionTwice() async throws {
        let log = EventLog()
        let coordinator = makeCoordinator(log: log)
        let engine = FakePlaybackEngine()
        let (item, source, resolved) = try makeFixture()

        await coordinator.start(item: item, source: source, resolvedSource: resolved, using: engine)
        await coordinator.stop()
        await coordinator.stop()

        XCTAssertEqual(engine.stopCallCount, 1)
        XCTAssertEqual(log.values.filter { $0 == "started" }.count, 1)
        XCTAssertEqual(log.values.filter { $0 == "stopped:0.0" }.count, 1)
    }


    func testSeekClampsToKnownDurationAndReportsClampedPosition() async throws {
        let log = EventLog()
        let coordinator = makeCoordinator(log: log)
        let engine = FakePlaybackEngine()
        let (item, source, resolved) = try makeFixture()

        await coordinator.start(item: item, source: source, resolvedSource: resolved, using: engine)
        await coordinator.seek(to: 500)

        XCTAssertEqual(engine.currentSnapshot.position, 120)
        XCTAssertEqual(coordinator.snapshot.position, 120)
        XCTAssertEqual(log.values.last, "progress:120.0")
        await coordinator.stop()
    }

    func testSeekRejectsNegativeAndNonFinitePositions() async throws {
        let log = EventLog()
        let coordinator = makeCoordinator(log: log)
        let engine = FakePlaybackEngine()
        let (item, source, resolved) = try makeFixture()

        await coordinator.start(item: item, source: source, resolvedSource: resolved, using: engine)
        await coordinator.seek(to: -1)
        XCTAssertEqual(engine.currentSnapshot.position, 0)
        XCTAssertEqual(coordinator.lastError, "Sökpositionen är ogiltig.")

        await coordinator.seek(to: .infinity)
        XCTAssertEqual(engine.currentSnapshot.position, 0)
        XCTAssertEqual(coordinator.lastError, "Sökpositionen är ogiltig.")
        await coordinator.stop()
    }

    func testTrackSelectionUpdatesSnapshotAndReportsProgress() async throws {
        let log = EventLog()
        let coordinator = makeCoordinator(log: log)
        let engine = FakePlaybackEngine()
        let (item, source, resolved) = try makeFixture()

        await coordinator.start(item: item, source: source, resolvedSource: resolved, using: engine)
        await coordinator.selectAudioTrack(index: 2)
        await coordinator.selectSubtitleTrack(index: 4)

        XCTAssertEqual(coordinator.snapshot.selectedAudioStreamIndex, 2)
        XCTAssertEqual(coordinator.snapshot.selectedSubtitleStreamIndex, 4)
        XCTAssertEqual(log.values.filter { $0 == "progress:0.0" }.count, 2)
        await coordinator.stop()
    }


    func testLatePrepareFromPreviousSessionCannotReplaceNewSession() async throws {
        let log = EventLog()
        let coordinator = makeCoordinator(log: log)
        let oldEngine = FakePlaybackEngine()
        oldEngine.suspendPrepare = true
        let newEngine = FakePlaybackEngine()
        let (item, source, resolved) = try makeFixture()

        let prepareStarted = expectation(description: "Old engine prepare started")
        oldEngine.onPrepareStarted = { prepareStarted.fulfill() }
        let oldStartTask = Task {
            await coordinator.start(item: item, source: source, resolvedSource: resolved, using: oldEngine)
        }
        await fulfillment(of: [prepareStarted], timeout: 3)

        await coordinator.start(item: item, source: source, resolvedSource: resolved, using: newEngine)
        XCTAssertTrue(coordinator.isActive)
        XCTAssertEqual(coordinator.snapshot.status, .playing)
        XCTAssertEqual(oldEngine.stopCallCount, 1)
        XCTAssertEqual(newEngine.stopCallCount, 0)
        XCTAssertEqual(log.values.filter { $0 == "started" }.count, 1)

        oldEngine.releasePendingPrepare()
        await oldStartTask.value

        XCTAssertTrue(coordinator.isActive)
        XCTAssertEqual(coordinator.snapshot.status, .playing)
        XCTAssertEqual(newEngine.stopCallCount, 0)
        XCTAssertEqual(log.values.filter { $0 == "started" }.count, 1)
        await coordinator.stop()
    }

    func testLateSeekFromPreviousSessionCannotMutateReplacementSession() async throws {
        let log = EventLog()
        let coordinator = makeCoordinator(log: log)
        let oldEngine = FakePlaybackEngine()
        oldEngine.suspendSeek = true
        let newEngine = FakePlaybackEngine()
        let (item, source, resolved) = try makeFixture()

        await coordinator.start(item: item, source: source, resolvedSource: resolved, using: oldEngine)

        let seekStarted = expectation(description: "Old engine seek started")
        oldEngine.onSeekStarted = { seekStarted.fulfill() }
        let seekTask = Task { await coordinator.seek(to: 77) }
        await fulfillment(of: [seekStarted], timeout: 3)

        await coordinator.start(item: item, source: source, resolvedSource: resolved, using: newEngine)
        XCTAssertTrue(coordinator.isActive)
        XCTAssertEqual(coordinator.snapshot.status, .playing)
        XCTAssertEqual(newEngine.stopCallCount, 0)
        XCTAssertEqual(oldEngine.stopCallCount, 1)

        let eventCountBeforeLateCompletion = log.values.count
        oldEngine.releasePendingSeek()
        await seekTask.value

        XCTAssertTrue(coordinator.isActive)
        XCTAssertEqual(coordinator.snapshot.status, .playing)
        XCTAssertEqual(coordinator.snapshot.position, 0)
        XCTAssertEqual(log.values.count, eventCountBeforeLateCompletion)
        await coordinator.stop()
    }

    private func makeCoordinator(log: EventLog) -> PlaybackCoordinator {
        PlaybackCoordinator(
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
    var suspendSeek = false
    var onSeekStarted: (() -> Void)?
    var suspendPrepare = false
    var onPrepareStarted: (() -> Void)?
    private var pendingSeek: CheckedContinuation<Void, Never>?
    private var pendingPrepare: CheckedContinuation<Void, Never>?

    func prepare(_ source: ResolvedPlaybackSource) async throws {
        if let prepareError { throw prepareError }
        if suspendPrepare {
            await withCheckedContinuation { continuation in
                pendingPrepare = continuation
                onPrepareStarted?()
            }
        }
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
        if suspendSeek {
            await withCheckedContinuation { continuation in
                pendingSeek = continuation
                onSeekStarted?()
            }
        }
        currentSnapshot.position = position
    }

    func releasePendingSeek() {
        pendingSeek?.resume()
        pendingSeek = nil
    }

    func releasePendingPrepare() {
        pendingPrepare?.resume()
        pendingPrepare = nil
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
