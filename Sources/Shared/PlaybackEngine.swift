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


/// A downloaded subtitle file tied to the exact Jellyfin source it belongs to.
/// The URL points to an app-private local file and is passed to the playback engine.
struct ExternalSubtitleAsset: Codable, Equatable, Identifiable {
    let id: UUID
    let itemID: String
    let mediaSourceID: String
    let fileURL: URL
    let displayName: String
    let format: String

    init(
        id: UUID = UUID(),
        itemID: String,
        mediaSourceID: String,
        fileURL: URL,
        displayName: String,
        format: String
    ) {
        self.id = id
        self.itemID = itemID
        self.mediaSourceID = mediaSourceID
        self.fileURL = fileURL
        self.displayName = displayName
        self.format = format.lowercased()
    }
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
    func loadExternalSubtitle(_ subtitle: ExternalSubtitleAsset) async throws
    func disableExternalSubtitles() async throws
    func stop() async
}

enum PlaybackEngineError: LocalizedError {
    case notPrepared
    case unsupportedTrackSelection
    case unsupportedSeeking
    case invalidPreparedState
    case engineFailed(String)

    var errorDescription: String? {
        switch self {
        case .notPrepared:
            return "Ingen uppspelningskälla är förberedd."
        case .unsupportedTrackSelection:
            return "Den valda spelarmotorn stöder inte spårvalet."
        case .unsupportedSeeking:
            return "Det går inte att söka i den här strömmen."
        case .invalidPreparedState:
            return "Spelarmotorn blev inte redo efter att uppspelningskällan förberetts."
        case .engineFailed(let message):
            return message.isEmpty ? "Spelarmotorn rapporterade ett uppspelningsfel." : message
        }
    }
}
