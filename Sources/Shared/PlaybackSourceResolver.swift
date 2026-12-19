import Foundation

enum PlaybackSourceResolutionError: LocalizedError {
    case missingStreamAddress
    case unsupportedAddress
    case invalidServerAddress
    case invalidHTTPHeaders

    var errorDescription: String? {
        switch self {
        case .missingStreamAddress:
            return "Den valda versionen saknar en spelbar strömadress."
        case .unsupportedAddress:
            return "Servern returnerade en adress som inte kan spelas direkt på enheten."
        case .invalidServerAddress:
            return "Serveradressen kunde inte användas för att skapa uppspelningsadressen."
        case .invalidHTTPHeaders:
            return "Versionen innehåller ogiltiga eller motstridiga HTTP-headers."
        }
    }
}

/// Canonical origin to which source-required headers may be attached.
/// Redirects to another origin must not inherit these headers automatically.
struct PlaybackHTTPOrigin: Equatable {
    let scheme: String
    let host: String
    let port: Int?

    init?(url: URL) {
        guard let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              let host = url.host?.lowercased(),
              Self.hasValidPort(url.port) else { return nil }
        self.scheme = scheme
        self.host = host
        let effectivePort = url.port ?? (scheme == "https" ? 443 : 80)
        self.port = (scheme == "https" && effectivePort == 443)
            || (scheme == "http" && effectivePort == 80)
            ? nil
            : effectivePort
    }

    func matches(_ url: URL) -> Bool {
        guard let other = PlaybackHTTPOrigin(url: url) else { return false }
        return self == other
    }

    private static func hasValidPort(_ port: Int?) -> Bool {
        guard let port else { return true }
        return (1...65_535).contains(port)
    }
}

/// A player-engine-neutral description of one exact Jellyfin/AIOStreams source.
/// Keep source identity and required headers intact when handing this to an engine.
struct ResolvedPlaybackSource {
    let itemID: String
    let mediaSourceID: String
    let playSessionID: String?
    let url: URL
    private let requiredHTTPHeaders: [String: String]
    /// Required headers are scoped to this origin; never forward them blindly across redirects.
    let httpHeaderOrigin: PlaybackHTTPOrigin
    let protocolName: String?
    let container: String?
    let usesTranscodingURL: Bool
    let supportsDirectPlay: Bool
    let supportsDirectStream: Bool
    let supportsTranscoding: Bool

    init(
        itemID: String,
        mediaSourceID: String,
        playSessionID: String?,
        url: URL,
        requiredHTTPHeaders: [String: String],
        httpHeaderOrigin: PlaybackHTTPOrigin,
        protocolName: String?,
        container: String?,
        usesTranscodingURL: Bool,
        supportsDirectPlay: Bool,
        supportsDirectStream: Bool,
        supportsTranscoding: Bool
    ) {
        self.itemID = itemID
        self.mediaSourceID = mediaSourceID
        self.playSessionID = playSessionID
        self.url = url
        self.requiredHTTPHeaders = requiredHTTPHeaders
        self.httpHeaderOrigin = httpHeaderOrigin
        self.protocolName = protocolName
        self.container = container
        self.usesTranscodingURL = usesTranscodingURL
        self.supportsDirectPlay = supportsDirectPlay
        self.supportsDirectStream = supportsDirectStream
        self.supportsTranscoding = supportsTranscoding
    }

    /// Returns source-required headers only for the exact original origin.
    /// Call this for every request, including redirects and HLS/DASH child resources.
    func headers(for requestURL: URL) -> [String: String] {
        httpHeaderOrigin.matches(requestURL) ? requiredHTTPHeaders : [:]
    }

    /// Checks whether a request URL may receive the source's required headers.
    /// Exposed separately so redirect/manifest handling can be tested without
    /// inspecting or copying any secret header values.
    func permitsRequiredHeaders(for requestURL: URL) -> Bool {
        httpHeaderOrigin.matches(requestURL)
    }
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
              server.host != nil,
              server.port.map({ (1...65_535).contains($0) }) ?? true,
              server.user == nil,
              server.password == nil,
              server.fragment == nil else {
            throw PlaybackSourceResolutionError.invalidServerAddress
        }

        // Prefer the server-provided transcoding URL only when direct play is
        // unavailable. Otherwise retain the selected source's original path.
        let transcodingAddress = source.transcodingURL?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let useTranscodingURL = source.supportsDirectPlay != true
            && transcodingAddress?.isEmpty == false
        let rawAddress = useTranscodingURL ? transcodingAddress : source.path

        guard let rawAddress else {
            throw PlaybackSourceResolutionError.missingStreamAddress
        }
        let trimmedAddress = rawAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedAddress.isEmpty else {
            throw PlaybackSourceResolutionError.missingStreamAddress
        }

        guard let resolved = URL(string: trimmedAddress, relativeTo: server)?.absoluteURL,
              let resolvedScheme = resolved.scheme?.lowercased(),
              ["http", "https"].contains(resolvedScheme),
              resolved.host != nil,
              resolved.port.map({ (1...65_535).contains($0) }) ?? true,
              resolved.user == nil,
              resolved.password == nil,
              resolved.fragment == nil else {
            throw PlaybackSourceResolutionError.unsupportedAddress
        }

        let headers = try validatedHTTPHeaders(source.requiredHTTPHeaders ?? [:])
        guard let headerOrigin = PlaybackHTTPOrigin(url: resolved) else {
            throw PlaybackSourceResolutionError.unsupportedAddress
        }

        return ResolvedPlaybackSource(
            itemID: itemID,
            mediaSourceID: source.id,
            playSessionID: playSessionID,
            url: resolved,
            requiredHTTPHeaders: headers,
            httpHeaderOrigin: headerOrigin,
            protocolName: source.protocolName,
            container: useTranscodingURL ? source.transcodingContainer ?? source.container : source.container,
            usesTranscodingURL: useTranscodingURL,
            supportsDirectPlay: source.supportsDirectPlay == true,
            supportsDirectStream: source.supportsDirectStream == true,
            supportsTranscoding: source.supportsTranscoding == true
        )
    }
    /// Validate header syntax before handing untrusted server metadata to a
    /// playback engine. Never include header values in thrown errors or logs.
    private static func validatedHTTPHeaders(_ headers: [String: String]) throws -> [String: String] {
        var normalizedNames = Set<String>()

        let transportManagedHeaders: Set<String> = [
            "connection",
            "content-length",
            "host",
            "keep-alive",
            "proxy-authenticate",
            "proxy-authorization",
            "te",
            "trailer",
            "transfer-encoding",
            "upgrade"
        ]

        for (name, value) in headers {
            let normalizedName = name.lowercased()
            let bytes = Array(name.utf8)
            guard !bytes.isEmpty,
                  bytes.allSatisfy(isHTTPTokenByte),
                  !transportManagedHeaders.contains(normalizedName),
                  normalizedNames.insert(normalizedName).inserted else {
                throw PlaybackSourceResolutionError.invalidHTTPHeaders
            }

            // HTTP field values may contain horizontal tabs and visible /
            // obs-text bytes, but never line breaks or other control bytes.
            guard value.utf8.allSatisfy({ byte in
                byte == 0x09 || byte >= 0x20 && byte != 0x7F
            }) else {
                throw PlaybackSourceResolutionError.invalidHTTPHeaders
            }
        }

        return headers
    }

    private static func isHTTPTokenByte(_ byte: UInt8) -> Bool {
        switch byte {
        case 0x30...0x39, 0x41...0x5A, 0x61...0x7A:
            return true
        case 0x21, 0x23...0x27, 0x2A, 0x2B, 0x2D, 0x2E,
             0x5E, 0x5F, 0x60, 0x7C, 0x7E:
            return true
        default:
            return false
        }
    }

}
