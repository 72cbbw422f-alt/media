import Foundation
import Combine

/// Owns one playback session and serializes its lifecycle reports to Jellyfin.
/// The coordinator deliberately knows nothing about SwiftUI or a concrete engine.
@MainActor
final class PlaybackCoordinator: ObservableObject {
    @Published private(set) var snapshot = PlaybackEngineSnapshot()
    @Published private(set) var isActive = false
    @Published private(set) var lastError: String?

    private let reportStarted: (JellyfinMediaItem, JellyfinMediaSource, String, Bool, String?) async -> Void
    private let reportProgress: (JellyfinMediaItem, JellyfinMediaSource, TimeInterval, Bool, String, Int?, Int?, String?) async -> Void
    private let reportStopped: (JellyfinMediaItem, JellyfinMediaSource, TimeInterval, Bool, String?) async -> Void

    private var engine: PlaybackEngine?
    private var currentItem: JellyfinMediaItem?
    private var currentSource: JellyfinMediaSource?
    private var currentPlayMethod = "DirectPlay"
    private var currentPlaySessionID: String?
    private var reportingTask: Task<Void, Never>?
    private var progressReportingTask: Task<Void, Never>?
    private var stoppingTask: Task<Void, Never>?
    private var requestedStartID = UUID()
    private var sessionID = UUID()

    init(
        reportStarted: @escaping (JellyfinMediaItem, JellyfinMediaSource, String, Bool, String?) async -> Void,
        reportProgress: @escaping (JellyfinMediaItem, JellyfinMediaSource, TimeInterval, Bool, String, Int?, Int?, String?) async -> Void,
        reportStopped: @escaping (JellyfinMediaItem, JellyfinMediaSource, TimeInterval, Bool, String?) async -> Void
    ) {
        self.reportStarted = reportStarted
        self.reportProgress = reportProgress
        self.reportStopped = reportStopped
    }

    /// Prepare and start a new source. Any previous session is stopped and
    /// reported before the new source becomes the active session.
    func start(
        item: JellyfinMediaItem,
        source: JellyfinMediaSource,
        resolvedSource: ResolvedPlaybackSource,
        using engine: PlaybackEngine
    ) async {
        let startRequestID = UUID()
        requestedStartID = startRequestID
        await stopCurrentSession()
        guard requestedStartID == startRequestID else { return }

        let newSessionID = UUID()
        sessionID = newSessionID
        currentItem = item
        currentSource = source
        currentPlaySessionID = resolvedSource.playSessionID
        self.engine = engine
        if resolvedSource.supportsDirectPlay {
            currentPlayMethod = "DirectPlay"
        } else if resolvedSource.supportsDirectStream {
            currentPlayMethod = "DirectStream"
        } else {
            currentPlayMethod = "Transcode"
        }
        lastError = nil
        isActive = true
        snapshot = PlaybackEngineSnapshot(status: .preparing)

        do {
            try await engine.prepare(resolvedSource)
            guard sessionID == newSessionID else { return }
            let preparedSnapshot = engine.snapshot
            if case .failed(let message) = preparedSnapshot.status {
                throw PlaybackEngineError.engineFailed(message)
            }
            guard preparedSnapshot.status == .ready || preparedSnapshot.status == .playing else {
                throw PlaybackEngineError.invalidPreparedState
            }
            snapshot = preparedSnapshot

            engine.play()
            guard sessionID == newSessionID else { return }
            snapshot = engine.snapshot
            if case .failed(let message) = snapshot.status {
                throw PlaybackEngineError.engineFailed(message)
            }
            await reportStarted(item, source, currentPlayMethod, snapshot.isSeekingAvailable, currentPlaySessionID)
            guard sessionID == newSessionID else { return }
            startReporting(for: newSessionID)
        } catch {
            guard sessionID == newSessionID else { return }
            lastError = error.localizedDescription
            // Preserve the engine's last known position before publishing the
            // failure state; replacing the snapshot first would reset position
            // to zero and send an inaccurate failed-stop report to Jellyfin.
            let failedSnapshot = engine.snapshot
            snapshot = PlaybackEngineSnapshot(
                status: .failed(error.localizedDescription),
                position: failedSnapshot.position,
                duration: failedSnapshot.duration,
                isSeekingAvailable: failedSnapshot.isSeekingAvailable,
                selectedAudioStreamIndex: failedSnapshot.selectedAudioStreamIndex,
                selectedSubtitleStreamIndex: failedSnapshot.selectedSubtitleStreamIndex
            )
            // A prepare/play failure can still leave native resources allocated.
            // Tear the engine down before releasing the session or reporting stop.
            engine.pause()
            await engine.stop()
            guard sessionID == newSessionID else { return }
            await reportStopped(item, source, failedSnapshot.position, true, currentPlaySessionID)
            clearSession(ifMatching: newSessionID)
        }
    }

    func pause() {
        guard isActive, let engine else { return }
        let commandSessionID = sessionID
        engine.pause()
        guard isActive, sessionID == commandSessionID else { return }
        snapshot = engine.snapshot
        Task { await reportCurrentSnapshot(for: commandSessionID) }
    }

    func resume() {
        guard isActive, let engine else { return }
        let commandSessionID = sessionID
        engine.play()
        guard isActive, sessionID == commandSessionID else { return }
        snapshot = engine.snapshot
        Task { await reportCurrentSnapshot(for: commandSessionID) }
    }

    func seek(to position: TimeInterval) async {
        guard isActive, let engine else { return }
        guard position.isFinite, position >= 0 else {
            lastError = "Sökpositionen är ogiltig."
            return
        }
        let commandSessionID = sessionID
        let currentDuration = engine.snapshot.duration
        let targetPosition = currentDuration.isFinite && currentDuration > 0
            ? min(position, currentDuration)
            : position
        do {
            try await engine.seek(to: targetPosition)
            // A replacement session may have started while seek suspended.
            // Never publish or report the old engine's result into that session.
            guard isActive, sessionID == commandSessionID, self.engine === engine else { return }
            snapshot = engine.snapshot
            await reportCurrentSnapshot(for: commandSessionID)
        } catch {
            guard isActive, sessionID == commandSessionID else { return }
            lastError = error.localizedDescription
        }
    }

    func selectAudioTrack(index: Int?) async {
        guard isActive, let engine else { return }
        let commandSessionID = sessionID
        do {
            try await engine.selectAudioTrack(index: index)
            guard isActive, sessionID == commandSessionID, self.engine === engine else { return }
            snapshot = engine.snapshot
            await reportCurrentSnapshot(for: commandSessionID)
        } catch {
            guard isActive, sessionID == commandSessionID else { return }
            lastError = error.localizedDescription
        }
    }

    func selectSubtitleTrack(index: Int?) async {
        guard isActive, let engine else { return }
        let commandSessionID = sessionID
        do {
            try await engine.selectSubtitleTrack(index: index)
            guard isActive, sessionID == commandSessionID, self.engine === engine else { return }
            snapshot = engine.snapshot
            await reportCurrentSnapshot(for: commandSessionID)
        } catch {
            guard isActive, sessionID == commandSessionID else { return }
            lastError = error.localizedDescription
        }
    }

    /// Reconcile the engine's current state when the app returns to the foreground.
    /// Background transitions deliberately do not pause or stop playback: the
    /// concrete engine and platform audio-session policy own that behavior.
    func applicationDidBecomeActive() async {
        guard isActive, let engine else { return }
        let activeSessionID = sessionID
        let refreshedSnapshot = engine.snapshot
        guard sessionID == activeSessionID else { return }

        switch refreshedSnapshot.status {
        case .ready, .playing, .paused:
            snapshot = refreshedSnapshot
            await reportCurrentSnapshot()
        case .idle, .preparing, .ended, .failed:
            // Do not send a potentially stale position for a non-playing state.
            snapshot = refreshedSnapshot
        }
    }

    func stop(failed: Bool = false) async {
        // Explicit stop cancels any start request that is still waiting for a
        // previous session to finish.
        requestedStartID = UUID()
        await stopCurrentSession(failed: failed)
    }

    private func stopCurrentSession(failed: Bool = false) async {
        // MainActor methods are re-entrant across await. Share one teardown
        // task so simultaneous stop requests cannot report/stop twice.
        if let stoppingTask {
            await stoppingTask.value
            return
        }

        let stoppingSessionID = UUID()
        sessionID = stoppingSessionID
        // Close the public control surface immediately. MainActor methods can
        // re-enter while teardown awaits network or native-engine work; without
        // this guard, a late pause/resume/seek could race the final snapshot.
        isActive = false
        reportingTask?.cancel()
        reportingTask = nil

        let item = currentItem
        let source = currentSource
        let activeEngine = engine
        let playMethod = currentPlayMethod
        let playSessionID = currentPlaySessionID

        let pendingProgressReport = progressReportingTask
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            // Let any already-started report finish before sending the final
            // progress and stopped events for this session.
            await pendingProgressReport?.value
            if let item, let source {
                activeEngine?.pause()
                let finalSnapshot: PlaybackEngineSnapshot
                if let activeEngine {
                    finalSnapshot = activeEngine.snapshot
                    self.snapshot = finalSnapshot
                    await self.reportProgress(
                        item, source, finalSnapshot.position,
                        finalSnapshot.status == .paused, playMethod,
                        finalSnapshot.selectedAudioStreamIndex, finalSnapshot.selectedSubtitleStreamIndex,
                        playSessionID
                    )
                    await activeEngine.stop()
                } else {
                    finalSnapshot = self.snapshot
                }
                await self.reportStopped(item, source, finalSnapshot.position, failed, playSessionID)
            } else if let activeEngine {
                await activeEngine.stop()
            }
            self.clearSession(ifMatching: stoppingSessionID)
        }
        stoppingTask = task
        await task.value
        stoppingTask = nil
    }

    private func startReporting(for id: UUID) {
        reportingTask?.cancel()
        reportingTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(15))
                } catch {
                    return
                }
                guard let self, self.sessionID == id, self.isActive else { return }
                await self.reportCurrentSnapshot()
                // The report can suspend while a replacement session starts.
                // Never inspect or stop that replacement from this old timer.
                guard self.sessionID == id, self.isActive else { return }
                let ended = self.snapshot.status == .ended
                let failed: Bool
                if case .failed = self.snapshot.status {
                    failed = true
                } else {
                    failed = false
                }
                if ended || failed {
                    await self.stop(failed: failed)
                    return
                }
            }
        }
    }

    private func reportCurrentSnapshot(for expectedSessionID: UUID? = nil) async {
        guard let item = currentItem, let source = currentSource, let engine else { return }
        let reportSessionID = sessionID
        if let expectedSessionID, expectedSessionID != reportSessionID { return }
        snapshot = engine.snapshot
        let reportSnapshot = snapshot
        let playMethod = currentPlayMethod
        let playSessionID = currentPlaySessionID
        let previousReport = progressReportingTask
        let nextReport = Task { @MainActor [weak self] in
            // Preserve event order: pause/resume/seek and periodic snapshots
            // must never overtake an earlier Jellyfin progress request.
            await previousReport?.value
            guard let self, self.sessionID == reportSessionID else { return }
            await self.reportProgress(
                item, source, reportSnapshot.position,
                reportSnapshot.status == .paused, playMethod,
                reportSnapshot.selectedAudioStreamIndex, reportSnapshot.selectedSubtitleStreamIndex,
                playSessionID
            )
        }
        progressReportingTask = nextReport
        await nextReport.value
    }

    private func clearSession(ifMatching id: UUID) {
        guard sessionID == id else { return }
        reportingTask?.cancel()
        reportingTask = nil
        // A completed report task belongs to the session being cleared.
        // Do not carry its task reference into the next playback session.
        progressReportingTask = nil
        engine = nil
        currentItem = nil
        currentSource = nil
        currentPlaySessionID = nil
        isActive = false
        snapshot = PlaybackEngineSnapshot()
    }
}
