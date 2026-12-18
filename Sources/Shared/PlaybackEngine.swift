import Foundation

enum PlaybackEngineStatus: Equatable {
    case idle
    case preparing
    case ready
    case playing
    case paused
    case ended
    case failed(String)
}

struct PlaybackEngineSnapshot: Equatable {
    var status: PlaybackEngineStatus = .idle
    var position: TimeInterval = 0
    var duration: TimeInterval = 0
    var isSeekingAvailable = false
    var selectedAudioStreamIndex: Int?
    var selectedSubtitleStreamIndex: Int?
}

/// Platform-specific engines (AVPlayer, VLCKit or a hybrid) implement this
/// contract. Jellyfin/AIOStreams models never leak into the view layer.
@MainActor
protocol PlaybackEngine: AnyObject {
    var snapshot: PlaybackEngineSnapshot { get }

    func prepare(_ source: ResolvedPlaybackSource) async throws
    func play()
    func pause()
    func seek(to position: TimeInterval) async throws
    func selectAudioTrack(index: Int?) async throws
    func selectSubtitleTrack(index: Int?) async throws
    func stop() async
}

enum PlaybackEngineError: LocalizedError {
    case notPrepared
    case unsupportedTrackSelection
    case unsupportedSeeking

    var errorDescription: String? {
        switch self {
        case .notPrepared:
            return "Ingen uppspelningskälla är förberedd."
        case .unsupportedTrackSelection:
            return "Den valda spelarmotorn stöder inte spårvalet."
        case .unsupportedSeeking:
            return "Det går inte att söka i den här strömmen."
        }
    }
}
