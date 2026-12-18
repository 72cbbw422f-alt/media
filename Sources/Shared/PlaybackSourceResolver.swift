import Foundation

enum PlaybackSourceResolutionError: LocalizedError {
    case missingStreamAddress
    case unsupportedAddress
    case invalidServerAddress

    var errorDescription: String? {
        switch self {
        case .missingStreamAddress:
            return "Den valda versionen saknar en spelbar strömadress."
        case .unsupportedAddress:
            return "Servern returnerade en adress som inte kan spelas direkt på enheten."
        case .invalidServerAddress:
            return "Serveradressen kunde inte användas för att skapa uppspelningsadressen."
        }
    }
}

/// A player-engine-neutral description of one exact Jellyfin/AIOStreams source.
/// Keep source identity and required headers intact when handing this to an engine.
struct ResolvedPlaybackSource {
    let itemID: String
    let mediaSourceID: String
    let playSessionID: String?
    let url: URL
    let httpHeaders: [String: String]
    let protocolName: String?
    let container: String?
    let usesTranscodingURL: Bool
    let supportsDirectPlay: Bool
    let supportsDirectStream: Bool
    let supportsTranscoding: Bool
}

enum PlaybackSourceResolver {
    static func resolve(
        itemID: String,
        source: JellyfinMediaSource,
        playSessionID: String?,
        serverURL: String
    ) throws -> ResolvedPlaybackSource {
        guard let server = URL(string: serverURL),
              let scheme = server.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              server.host != nil else {
            throw PlaybackSourceResolutionError.invalidServerAddress
        }

        // Prefer the server-provided transcoding URL only when direct play is
        // unavailable. Otherwise retain the selected source's original path.
        let useTranscodingURL = source.supportsDirectPlay != true
            && source.transcodingURL?.isEmpty == false
        let rawAddress = useTranscodingURL ? source.transcodingURL : source.path

        guard let rawAddress, !rawAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PlaybackSourceResolutionError.missingStreamAddress
        }

        guard let resolved = URL(string: rawAddress, relativeTo: server)?.absoluteURL,
              let resolvedScheme = resolved.scheme?.lowercased(),
              ["http", "https"].contains(resolvedScheme),
              resolved.host != nil else {
            throw PlaybackSourceResolutionError.unsupportedAddress
        }

        return ResolvedPlaybackSource(
            itemID: itemID,
            mediaSourceID: source.id,
            playSessionID: playSessionID,
            url: resolved,
            httpHeaders: source.requiredHTTPHeaders ?? [:],
            protocolName: source.protocolName,
            container: useTranscodingURL ? source.transcodingContainer ?? source.container : source.container,
            usesTranscodingURL: useTranscodingURL,
            supportsDirectPlay: source.supportsDirectPlay == true,
            supportsDirectStream: source.supportsDirectStream == true,
            supportsTranscoding: source.supportsTranscoding == true
        )
    }
}
