import Foundation

struct JellyfinPublicInfo: Decodable {
    let serverName: String?
    let serverVersion: String?
    let id: String?
    let aiostreams: AIOStreamsCapabilities?

    enum CodingKeys: String, CodingKey {
        case serverName = "ServerName"
        case serverVersion = "Version"
        case id = "Id"
        case aiostreams
    }
}

struct AIOStreamsCapabilities: Decodable {
    let version: AIOStreamsVersion?
    let personal: Bool?
    let pinSignIn: Bool?
    let configureUrl: URL?
}

struct AIOStreamsVersion: Decodable {
    let tag: String?
    let channel: String?
    let commit: String?
}

struct JellyfinUser: Decodable {
    let id: String
    let name: String

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
    }
}

struct JellyfinAuthenticationResponse: Decodable {
    let user: JellyfinUser
    let accessToken: String
    let serverId: String?

    enum CodingKeys: String, CodingKey {
        case user = "User"
        case accessToken = "AccessToken"
        case serverId = "ServerId"
    }
}

enum JellyfinClientError: LocalizedError {
    case invalidURL
    case invalidResponse
    case httpError(Int, String)
    case missingToken

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Kontrollera serveradressen."
        case .invalidResponse: return "Servern skickade ett oväntat svar."
        case let .httpError(code, message): return message.isEmpty ? "Serverfel (\(code))." : message
        case .missingToken: return "Servern returnerade ingen inloggningstoken."
        }
    }
}

actor JellyfinClient {
    private let baseURL: URL
    private let session: URLSession
    private let clientName = "WATCHLIST PLAYER"
    private let clientVersion = "0.1.0"

    init(serverURL: String, session: URLSession = .shared) throws {
        let trimmed = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = URL(string: trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed),
              let scheme = parsed.scheme, ["http", "https"].contains(scheme),
              parsed.host != nil else {
            throw JellyfinClientError.invalidURL
        }
        self.baseURL = parsed
        self.session = session
    }

    func publicInfo() async throws -> JellyfinPublicInfo {
        try await request(path: "/System/Info/Public", method: "GET", token: nil, body: nil)
    }

    func authenticate(username: String, password: String, deviceID: String) async throws -> JellyfinAuthenticationResponse {
        let payload = AuthenticationRequest(Username: username, Pw: password)
        let body = try JSONEncoder().encode(payload)
        return try await request(
            path: "/Users/AuthenticateByName",
            method: "POST",
            token: nil,
            body: body,
            deviceID: deviceID
        )
    }

    func libraryItems(userID: String, token: String, limit: Int = 60) async throws -> [JellyfinMediaItem] {
        let query = [
            URLQueryItem(name: "IncludeItemTypes", value: "Movie,Series"),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "Fields", value: "Overview,Genres,ProductionYear,RunTimeTicks,PrimaryImageAspectRatio,UserData,ProviderIds"),
            URLQueryItem(name: "SortBy", value: "DateCreated,SortName"),
            URLQueryItem(name: "SortOrder", value: "Descending"),
            URLQueryItem(name: "Limit", value: String(limit))
        ]
        let response: JellyfinItemsResponse = try await request(
            path: "/Users/\(userID)/Items",
            method: "GET",
            token: token,
            body: nil,
            queryItems: query
        )
        return response.items
    }

    func seriesEpisodes(seriesID: String, userID: String, token: String) async throws -> [JellyfinMediaItem] {
        let query = [
            URLQueryItem(name: "UserId", value: userID),
            URLQueryItem(name: "Fields", value: "Overview,Genres,ProductionYear,RunTimeTicks,PrimaryImageAspectRatio,UserData,ProviderIds"),
            URLQueryItem(name: "SortBy", value: "ParentIndexNumber,IndexNumber"),
            URLQueryItem(name: "SortOrder", value: "Ascending")
        ]
        let response: JellyfinItemsResponse = try await request(
            path: "/Shows/\(seriesID)/Episodes",
            method: "GET",
            token: token,
            body: nil,
            queryItems: query
        )
        return response.items
    }

    func continueWatching(userID: String, token: String, limit: Int = 20) async throws -> [JellyfinMediaItem] {
        let query = [
            URLQueryItem(name: "Limit", value: String(limit)),
            URLQueryItem(name: "Fields", value: "Overview,Genres,ProductionYear,RunTimeTicks,PrimaryImageAspectRatio,UserData")
        ]
        let response: JellyfinItemsResponse = try await request(
            path: "/Users/\(userID)/Items/Resume",
            method: "GET",
            token: token,
            body: nil,
            queryItems: query
        )
        return response.items
    }

    func playbackInfo(
        itemID: String,
        userID: String,
        token: String,
        fresh: Bool = true,
        skipSubtitles: Bool = true,
        mediaSourceID: String? = nil
    ) async throws -> JellyfinPlaybackInfo {
        let payload = JellyfinPlaybackInfoRequest(
            userID: userID,
            isPlayback: true,
            autoOpenLiveStream: true,
            fresh: fresh,
            skipSubtitles: skipSubtitles,
            enableRequiredHTTPHeaders: true,
            enableTorrents: false,
            enableUsenet: false,
            enableYouTube: false,
            allVersions: true,
            mediaSourceID: mediaSourceID
        )
        let body = try JSONEncoder().encode(payload)
        return try await request(
            path: "/Items/\(itemID)/PlaybackInfo",
            method: "POST",
            token: token,
            body: body,
            queryItems: [URLQueryItem(name: "UserId", value: userID)]
        )
    }

    func reportPlaybackStart(
        itemID: String,
        mediaSourceID: String,
        playSessionID: String?,
        playMethod: String,
        canSeek: Bool,
        token: String
    ) async throws {
        let body = try JSONEncoder().encode(PlaybackStartReport(
            itemID: itemID,
            mediaSourceID: mediaSourceID,
            playSessionID: playSessionID,
            playMethod: playMethod,
            canSeek: canSeek
        ))
        try await requestNoContent(path: "/Sessions/Playing", token: token, body: body)
    }

    func reportPlaybackProgress(
        itemID: String,
        mediaSourceID: String,
        playSessionID: String?,
        positionTicks: Int64,
        isPaused: Bool,
        playMethod: String,
        audioStreamIndex: Int?,
        subtitleStreamIndex: Int?,
        token: String
    ) async throws {
        let body = try JSONEncoder().encode(PlaybackProgressReport(
            itemID: itemID,
            mediaSourceID: mediaSourceID,
            playSessionID: playSessionID,
            positionTicks: positionTicks,
            isPaused: isPaused,
            playMethod: playMethod,
            audioStreamIndex: audioStreamIndex,
            subtitleStreamIndex: subtitleStreamIndex
        ))
        try await requestNoContent(path: "/Sessions/Playing/Progress", token: token, body: body)
    }

    func reportPlaybackStopped(
        itemID: String,
        mediaSourceID: String,
        playSessionID: String?,
        positionTicks: Int64,
        failed: Bool,
        token: String
    ) async throws {
        let body = try JSONEncoder().encode(PlaybackStopReport(
            itemID: itemID,
            mediaSourceID: mediaSourceID,
            playSessionID: playSessionID,
            positionTicks: positionTicks,
            failed: failed
        ))
        try await requestNoContent(path: "/Sessions/Playing/Stopped", token: token, body: body)
    }

    private func requestNoContent(path: String, token: String, body: Data) async throws {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw JellyfinClientError.invalidURL
        }
        let basePath = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        components.path = basePath + (path.hasPrefix("/") ? path : "/" + path)
        guard let url = components.url else { throw JellyfinClientError.invalidURL }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = body
        // Playback lifecycle reports must not hold teardown for the full
        // general API timeout when the server is unreachable.
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "MediaBrowser Client=\"\(clientName)\", Device=\"Apple\", DeviceId=\"watchlist-player-device\", Version=\"\(clientVersion)\"",
            forHTTPHeaderField: "X-Emby-Authorization"
        )
        request.setValue(token, forHTTPHeaderField: "X-Emby-Token")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw JellyfinClientError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["Message"] as? String ?? ""
            throw JellyfinClientError.httpError(http.statusCode, message)
        }
    }

    private func request<T: Decodable>(
        path: String,
        method: String,
        token: String?,
        body: Data?,
        deviceID: String = "watchlist-player-device",
        queryItems: [URLQueryItem] = []
    ) async throws -> T {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw JellyfinClientError.invalidURL
        }
        let basePath = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        let suffix = path.hasPrefix("/") ? path : "/" + path
        components.path = basePath + suffix
        if !queryItems.isEmpty { components.queryItems = queryItems }
        guard let url = components.url else { throw JellyfinClientError.invalidURL }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "MediaBrowser Client=\"\(clientName)\", Device=\"Apple\", DeviceId=\"\(deviceID)\", Version=\"\(clientVersion)\"",
            forHTTPHeaderField: "X-Emby-Authorization"
        )
        if let token {
            request.setValue(token, forHTTPHeaderField: "X-Emby-Token")
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw JellyfinClientError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            let serverMessage = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["Message"] as? String ?? ""
            throw JellyfinClientError.httpError(http.statusCode, serverMessage)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw JellyfinClientError.invalidResponse
        }
    }
}

private struct AuthenticationRequest: Encodable {
    let Username: String
    let Pw: String
}

private struct JellyfinPlaybackInfoRequest: Encodable {
    let userID: String
    let isPlayback: Bool
    let autoOpenLiveStream: Bool
    let fresh: Bool
    let skipSubtitles: Bool
    let enableRequiredHTTPHeaders: Bool
    let enableTorrents: Bool
    let enableUsenet: Bool
    let enableYouTube: Bool
    let allVersions: Bool
    let mediaSourceID: String?

    enum CodingKeys: String, CodingKey {
        case userID = "UserId"
        case isPlayback = "IsPlayback"
        case autoOpenLiveStream = "AutoOpenLiveStream"
        case fresh = "Fresh"
        case skipSubtitles = "SkipSubtitles"
        case enableRequiredHTTPHeaders = "EnableRequiredHTTPHeaders"
        case enableTorrents = "EnableTorrents"
        case enableUsenet = "EnableUsenet"
        case enableYouTube = "EnableYouTube"
        case allVersions = "AllVersions"
        case mediaSourceID = "MediaSourceId"
    }
}

struct JellyfinPlaybackInfo: Decodable {
    let mediaSources: [JellyfinMediaSource]?
    let playSessionID: String?
    let errorCode: String?

    enum CodingKeys: String, CodingKey {
        case mediaSources = "MediaSources"
        case playSessionID = "PlaySessionId"
        case errorCode = "ErrorCode"
    }
}

struct JellyfinMediaSource: Decodable, Identifiable {
    let id: String
    let name: String?
    let path: String?
    let container: String?
    let size: Int64?
    let runTimeTicks: Int64?
    let mediaStreams: [JellyfinMediaStream]?
    let requiredHTTPHeaders: [String: String]?
    let protocolName: String?
    let supportsDirectPlay: Bool?
    let supportsDirectStream: Bool?
    let supportsTranscoding: Bool?
    let transcodingURL: String?
    let transcodingContainer: String?
    let aiostreams: AIOStreamsSourceInfo?

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
        case path = "Path"
        case container = "Container"
        case size = "Size"
        case runTimeTicks = "RunTimeTicks"
        case mediaStreams = "MediaStreams"
        case requiredHTTPHeaders = "RequiredHttpHeaders"
        case protocolName = "Protocol"
        case supportsDirectPlay = "SupportsDirectPlay"
        case supportsDirectStream = "SupportsDirectStream"
        case supportsTranscoding = "SupportsTranscoding"
        case transcodingURL = "TranscodingUrl"
        case transcodingContainer = "TranscodingContainer"
        case aiostreams
    }
}

struct AIOStreamsSourceInfo: Decodable {
    let id: String?
    let release: String?
    let name: String?
    let description: String?
    let filename: String?
    let folderName: String?
    let resolution: String?
    let quality: String?
    let encode: String?
    let releaseGroup: String?
    let indexer: String?
    let service: String?
    let addon: String?
    let audioTags: [String]?
    let audioChannels: [String]?
    let languages: [String]?
    let visualTags: [String]?
    let editions: [String]?
    let index: Int?
    let seMatched: String?
    let regexMatched: String?
    let seadex: String?
}

struct JellyfinMediaStream: Decodable, Identifiable {
    let index: Int
    let type: String?
    let codec: String?
    let language: String?
    let displayTitle: String?
    let isExternal: Bool?
    let isForced: Bool?
    let isHearingImpaired: Bool?
    let width: Int?
    let height: Int?
    let bitRate: Int?
    let channels: Int?
    let channelLayout: String?
    let profile: String?
    let colorTransfer: String?
    let colorPrimaries: String?

    var id: Int { index }

    enum CodingKeys: String, CodingKey {
        case index = "Index"
        case type = "Type"
        case codec = "Codec"
        case language = "Language"
        case displayTitle = "DisplayTitle"
        case isExternal = "IsExternal"
        case isForced = "IsForced"
        case isHearingImpaired = "IsHearingImpaired"
        case width = "Width"
        case height = "Height"
        case bitRate = "BitRate"
        case channels = "Channels"
        case channelLayout = "ChannelLayout"
        case profile = "Profile"
        case colorTransfer = "ColorTransfer"
        case colorPrimaries = "ColorPrimaries"
    }
}


private struct PlaybackStartReport: Encodable {
    let itemID: String
    let mediaSourceID: String
    let playSessionID: String?
    let playMethod: String
    let canSeek: Bool

    enum CodingKeys: String, CodingKey {
        case itemID = "ItemId"
        case mediaSourceID = "MediaSourceId"
        case playSessionID = "PlaySessionId"
        case playMethod = "PlayMethod"
        case canSeek = "CanSeek"
    }
}

private struct PlaybackProgressReport: Encodable {
    let itemID: String
    let mediaSourceID: String
    let playSessionID: String?
    let positionTicks: Int64
    let isPaused: Bool
    let playMethod: String
    let audioStreamIndex: Int?
    let subtitleStreamIndex: Int?

    enum CodingKeys: String, CodingKey {
        case itemID = "ItemId"
        case mediaSourceID = "MediaSourceId"
        case playSessionID = "PlaySessionId"
        case positionTicks = "PositionTicks"
        case isPaused = "IsPaused"
        case playMethod = "PlayMethod"
        case audioStreamIndex = "AudioStreamIndex"
        case subtitleStreamIndex = "SubtitleStreamIndex"
    }
}

private struct PlaybackStopReport: Encodable {
    let itemID: String
    let mediaSourceID: String
    let playSessionID: String?
    let positionTicks: Int64
    let failed: Bool

    enum CodingKeys: String, CodingKey {
        case itemID = "ItemId"
        case mediaSourceID = "MediaSourceId"
        case playSessionID = "PlaySessionId"
        case positionTicks = "PositionTicks"
        case failed = "Failed"
    }
}
