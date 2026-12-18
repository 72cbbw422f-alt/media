import Foundation

struct SubtitleSearchQuery {
    let title: String
    let year: Int?
    let language: String
    let mediaType: String
    let imdbID: String?
    let tmdbID: String?
    let seasonNumber: Int?
    let episodeNumber: Int?

    init(
        title: String,
        year: Int? = nil,
        language: String = "sv",
        mediaType: String = "movie",
        imdbID: String? = nil,
        tmdbID: String? = nil,
        seasonNumber: Int? = nil,
        episodeNumber: Int? = nil
    ) {
        self.title = title
        self.year = year
        self.language = language
        self.mediaType = mediaType
        self.imdbID = imdbID
        self.tmdbID = tmdbID
        self.seasonNumber = seasonNumber
        self.episodeNumber = episodeNumber
    }
}

struct SubtitleSearchResponse: Decodable {
    let data: [OpenSubtitleRecord]
}

struct OpenSubtitleRecord: Decodable, Identifiable {
    let id: String
    let attributes: OpenSubtitleAttributes
}

struct OpenSubtitleAttributes: Decodable {
    let language: String?
    let downloadCount: Int?
    let hearingImpaired: Bool?
    let trusted: Bool?
    let aiTranslated: Bool?
    let machineTranslated: Bool?
    let release: String?
    let fps: Double?
    let featureDetails: OpenSubtitleFeature?
    let files: [OpenSubtitleFile]?

    enum CodingKeys: String, CodingKey {
        case language
        case downloadCount = "download_count"
        case hearingImpaired = "hearing_impaired"
        case trusted = "from_trusted"
        case aiTranslated = "ai_translated"
        case machineTranslated = "machine_translated"
        case release, fps
        case featureDetails = "feature_details"
        case files
    }
}

struct OpenSubtitleFeature: Decodable {
    let title: String?
    let year: Int?
    let seasonNumber: Int?
    let episodeNumber: Int?

    enum CodingKeys: String, CodingKey {
        case title, year
        case seasonNumber = "season_number"
        case episodeNumber = "episode_number"
    }
}

struct OpenSubtitleFile: Decodable, Identifiable {
    let fileID: Int
    let fileName: String?

    var id: Int { fileID }

    enum CodingKeys: String, CodingKey {
        case fileID = "file_id"
        case fileName = "file_name"
    }
}

struct OpenSubtitleLoginResponse: Decodable {
    let token: String
    let baseURL: String?

    enum CodingKeys: String, CodingKey {
        case token
        case baseURL = "base_url"
    }
}

struct OpenSubtitleSession {
    let token: String
    let apiHost: String
}

struct OpenSubtitleDownloadResponse: Decodable {
    let link: URL
    let fileName: String

    enum CodingKeys: String, CodingKey {
        case link
        case fileName = "file_name"
    }
}

enum OpenSubtitlesError: LocalizedError {
    case missingAPIKey
    case invalidDownloadURL
    case invalidResponse
    case unsupportedSubtitleFormat
    case missingAccountToken
    case subtitleTooLarge
    case invalidSubtitlePayload
    case httpError(Int)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey: return "Undertextssökning är inte konfigurerad ännu."
        case .invalidDownloadURL: return "OpenSubtitles returnerade ingen giltig nedladdningslänk."
        case .invalidResponse: return "OpenSubtitles skickade ett oväntat svar."
        case .unsupportedSubtitleFormat: return "Undertexten har ett format som appen inte kan hantera."
        case .missingAccountToken: return "Logga in på OpenSubtitles för att kunna ladda ned undertexter."
        case .subtitleTooLarge: return "Undertextfilen är större än appens tillåtna gräns på 10 MB."
        case .invalidSubtitlePayload: return "OpenSubtitles-filen innehåller inte giltig UTF-8-text."
        case let .httpError(code): return "OpenSubtitles-fel (\(code))."
        }
    }
}

/// OpenSubtitles REST API client. The application API key is supplied at runtime
/// and must never be committed to the repository.
actor OpenSubtitlesClient {
    private let apiKey: String
    private let session: URLSession
    private let authorizationToken: String?
    private let baseURL: URL

    private static let defaultAPIHost = "api.opensubtitles.com"
    private static let supportedAPIHosts: Set<String> = [
        "api.opensubtitles.com",
        "vip-api.opensubtitles.com"
    ]

    init(
        apiKey: String,
        authorizationToken: String? = nil,
        apiHost: String = OpenSubtitlesClient.defaultAPIHost,
        session: URLSession = .shared
    ) throws {
        let cleaned = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedHost = apiHost.lowercased()
        guard !cleaned.isEmpty else { throw OpenSubtitlesError.missingAPIKey }
        guard Self.supportedAPIHosts.contains(normalizedHost),
              let endpoint = URL(string: "https://\(normalizedHost)/api/v1") else {
            throw OpenSubtitlesError.invalidResponse
        }
        self.apiKey = cleaned
        self.authorizationToken = authorizationToken?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.baseURL = endpoint
        self.session = session
    }

    func login(username: String, password: String) async throws -> OpenSubtitleSession {
        let cleanUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanUsername.isEmpty, !password.isEmpty else {
            throw OpenSubtitlesError.invalidResponse
        }

        var request = URLRequest(url: baseURL.appending(path: "login"))
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "Api-Key")
        request.setValue("WATCHLIST PLAYER v0.1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "username": cleanUsername,
            "password": password
        ])

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw OpenSubtitlesError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw OpenSubtitlesError.httpError(http.statusCode) }
        let result = try JSONDecoder().decode(OpenSubtitleLoginResponse.self, from: data)
        guard !result.token.isEmpty else { throw OpenSubtitlesError.invalidResponse }
        let host = result.baseURL?.lowercased() ?? Self.defaultAPIHost
        guard Self.supportedAPIHosts.contains(host) else {
            throw OpenSubtitlesError.invalidResponse
        }
        return OpenSubtitleSession(token: result.token, apiHost: host)
    }

    func search(_ query: SubtitleSearchQuery) async throws -> [OpenSubtitleRecord] {
        let normalizedTitle = query.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedTitle.isEmpty else { return [] }

        var parameters = [
            URLQueryItem(name: "languages", value: query.language.lowercased()),
            URLQueryItem(name: "type", value: query.mediaType.lowercased())
        ]
        if let imdbID = query.imdbID, !imdbID.isEmpty {
            let numericID = imdbID.lowercased().hasPrefix("tt") ? String(imdbID.dropFirst(2)) : imdbID
            parameters.append(URLQueryItem(name: "imdb_id", value: numericID))
        } else if let tmdbID = query.tmdbID, !tmdbID.isEmpty {
            parameters.append(URLQueryItem(name: "tmdb_id", value: tmdbID))
        } else {
            parameters.append(URLQueryItem(name: "query", value: normalizedTitle))
            if let year = query.year {
                parameters.append(URLQueryItem(name: "year", value: String(year)))
            }
        }
        if query.mediaType.lowercased() == "episode" {
            if let seasonNumber = query.seasonNumber {
                parameters.append(URLQueryItem(name: "season_number", value: String(seasonNumber)))
            }
            if let episodeNumber = query.episodeNumber {
                parameters.append(URLQueryItem(name: "episode_number", value: String(episodeNumber)))
            }
        }
        parameters.sort { $0.name < $1.name }

        var components = URLComponents(url: baseURL.appending(path: "subtitles"), resolvingAgainstBaseURL: false)!
        components.queryItems = parameters
        guard let url = components.url else { throw OpenSubtitlesError.invalidResponse }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(apiKey, forHTTPHeaderField: "Api-Key")
        if let authorizationToken, !authorizationToken.isEmpty {
            request.setValue("Bearer \(authorizationToken)", forHTTPHeaderField: "Authorization")
        }
        request.setValue("WATCHLIST PLAYER v0.1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw OpenSubtitlesError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw OpenSubtitlesError.httpError(http.statusCode) }
        let records = try JSONDecoder().decode(SubtitleSearchResponse.self, from: data).data
        return rankedEpisodeResults(records, for: query)
    }

    /// Keep every provider result, but put exact episode metadata ahead of
    /// ambiguous or conflicting matches. Unknown metadata is never discarded.
    private func rankedEpisodeResults(
        _ records: [OpenSubtitleRecord],
        for query: SubtitleSearchQuery
    ) -> [OpenSubtitleRecord] {
        guard query.mediaType.lowercased() == "episode",
              query.seasonNumber != nil || query.episodeNumber != nil else {
            return records
        }

        func rank(_ record: OpenSubtitleRecord) -> Int {
            guard let details = record.attributes.featureDetails else { return 1 }

            var hasComparableMetadata = false
            var hasMismatch = false

            if let expectedSeason = query.seasonNumber,
               let actualSeason = details.seasonNumber {
                hasComparableMetadata = true
                hasMismatch = hasMismatch || expectedSeason != actualSeason
            }

            if let expectedEpisode = query.episodeNumber,
               let actualEpisode = details.episodeNumber {
                hasComparableMetadata = true
                hasMismatch = hasMismatch || expectedEpisode != actualEpisode
            }

            guard hasComparableMetadata else { return 1 }
            return hasMismatch ? 2 : 0
        }

        return records.enumerated()
            .sorted { lhs, rhs in
                let leftRank = rank(lhs.element)
                let rightRank = rank(rhs.element)
                if leftRank != rightRank { return leftRank < rightRank }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    func download(fileID: Int, format: String = "srt") async throws -> (fileName: String, data: Data) {
        var request = URLRequest(url: baseURL.appending(path: "download"))
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "Api-Key")
        if let authorizationToken, !authorizationToken.isEmpty {
            request.setValue("Bearer \(authorizationToken)", forHTTPHeaderField: "Authorization")
        }
        request.setValue("WATCHLIST PLAYER v0.1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "file_id": fileID,
            "sub_format": format
        ])

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw OpenSubtitlesError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw OpenSubtitlesError.httpError(http.statusCode) }
        let downloadResponse = try JSONDecoder().decode(OpenSubtitleDownloadResponse.self, from: data)

        guard downloadResponse.link.scheme?.lowercased() == "https",
              downloadResponse.link.user == nil,
              downloadResponse.link.password == nil else {
            throw OpenSubtitlesError.invalidDownloadURL
        }

        // Download to a temporary file first so an unexpectedly large or
        // malformed provider response cannot be loaded wholesale into memory.
        let (temporaryURL, downloadHTTP) = try await session.download(from: downloadResponse.link)
        guard let downloadStatus = downloadHTTP as? HTTPURLResponse,
              (200..<300).contains(downloadStatus.statusCode) else {
            throw OpenSubtitlesError.invalidDownloadURL
        }
        let attributes = try FileManager.default.attributesOfItem(atPath: temporaryURL.path)
        let fileSize = (attributes[.size] as? NSNumber)?.intValue ?? 0
        guard fileSize > 0 else { throw OpenSubtitlesError.invalidSubtitlePayload }
        guard fileSize <= 10 * 1024 * 1024 else { throw OpenSubtitlesError.subtitleTooLarge }

        let subtitleData = try Data(contentsOf: temporaryURL)
        guard String(data: subtitleData, encoding: .utf8) != nil else {
            throw OpenSubtitlesError.invalidSubtitlePayload
        }
        return (downloadResponse.fileName, subtitleData)
    }
}
