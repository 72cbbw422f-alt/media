import SwiftUI

@MainActor
final class AppState: ObservableObject {
    @Published var serverURL = ""
    @Published var username = ""
    @Published var isConnecting = false
    @Published var isAuthenticated = false
    @Published var isLoadingLibrary = false
    @Published var isLoadingVersions = false
    @Published var isLoadingSubtitles = false
    @Published var serverName: String?
    @Published var serverVersion: String?
    @Published var aiostreamsVersion: String?
    @Published var errorMessage: String?
    @Published var libraryError: String?
    @Published var playbackError: String?
    @Published var mediaItems: [JellyfinMediaItem] = []
    @Published var continueWatching: [JellyfinMediaItem] = []
    @Published var seriesEpisodes: [JellyfinMediaItem] = []
    @Published var isLoadingEpisodes = false
    @Published var selectedSources: [JellyfinMediaSource] = []
    @Published var playbackPlaySessionID: String?
    @Published var resolvedPlaybackSource: ResolvedPlaybackSource?
    @Published var selectedSubtitleTracks: [JellyfinMediaStream] = []
    @Published var externalSubtitleResults: [OpenSubtitleRecord] = []
    @Published var isSearchingExternalSubtitles = false
    @Published var subtitleSearchError: String?
    @Published var isDownloadingExternalSubtitle = false
    @Published var isAuthenticatingSubtitleProvider = false
    @Published var subtitleProviderAccountStatus: String?
    @Published var downloadingSubtitleID: String?
    @Published var downloadedExternalSubtitleURL: URL?
    @Published var downloadedExternalSubtitleName: String?
    @Published var downloadedSubtitleMediaSourceID: String?
    @Published var downloadedExternalSubtitleAsset: ExternalSubtitleAsset?
    @Published var subtitleDownloadStatus: String?
    @Published var preferredAppearance = "system"

    private var accessToken: String?
    private var userID: String?
    private var client: JellyfinClient?

    lazy var playbackCoordinator = PlaybackCoordinator(
        reportStarted: { [weak self] item, source, method, canSeek, sessionID in
            guard let self else { return }
            await self.reportPlaybackStarted(
                for: item, source: source, playMethod: method,
                canSeek: canSeek, playSessionID: sessionID
            )
        },
        reportProgress: { [weak self] item, source, position, paused, method, audio, subtitle, sessionID in
            guard let self else { return }
            await self.reportPlaybackProgress(
                for: item, source: source, position: position, isPaused: paused,
                playMethod: method, audioStreamIndex: audio,
                subtitleStreamIndex: subtitle, playSessionID: sessionID
            )
        },
        reportStopped: { [weak self] item, source, position, failed, sessionID in
            guard let self else { return }
            await self.reportPlaybackStopped(
                for: item, source: source, position: position,
                failed: failed, playSessionID: sessionID
            )
        }
    )

    private static let subtitleAssetMetadataFilename = "downloaded-subtitle.json"

    init() {
        restoreDownloadedSubtitleAsset()
    }

    private func subtitleStorageDirectory() throws -> URL {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return support.appendingPathComponent("ExternalSubtitles", isDirectory: true)
    }

    private func persistDownloadedSubtitleAsset(_ asset: ExternalSubtitleAsset) throws {
        let directory = try subtitleStorageDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let metadataURL = directory.appendingPathComponent(Self.subtitleAssetMetadataFilename)
        let data = try JSONEncoder().encode(asset)
        try data.write(to: metadataURL, options: .atomic)
    }

    private func restoreDownloadedSubtitleAsset() {
        do {
            let directory = try subtitleStorageDirectory()
            let metadataURL = directory.appendingPathComponent(Self.subtitleAssetMetadataFilename)
            let data = try Data(contentsOf: metadataURL)
            let asset = try JSONDecoder().decode(ExternalSubtitleAsset.self, from: data)
            let expectedPrefix = directory.standardizedFileURL.path + "/"
            let assetPath = asset.fileURL.standardizedFileURL.path
            guard assetPath.hasPrefix(expectedPrefix),
                  FileManager.default.fileExists(atPath: assetPath) else {
                try? FileManager.default.removeItem(at: metadataURL)
                return
            }
            downloadedExternalSubtitleAsset = asset
            downloadedExternalSubtitleURL = asset.fileURL
            downloadedExternalSubtitleName = asset.displayName
            downloadedSubtitleMediaSourceID = asset.mediaSourceID
        } catch {
            // Missing or invalid metadata simply means no subtitle is restored.
        }
    }

    private func removeManagedSubtitleFile(at url: URL) {
        guard let directory = try? subtitleStorageDirectory() else { return }
        let expectedPrefix = directory.standardizedFileURL.path + "/"
        let filePath = url.standardizedFileURL.path
        guard filePath.hasPrefix(expectedPrefix) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    private func clearDownloadedSubtitleAsset() {
        if let asset = downloadedExternalSubtitleAsset,
           let directory = try? subtitleStorageDirectory() {
            let expectedPrefix = directory.standardizedFileURL.path + "/"
            let assetPath = asset.fileURL.standardizedFileURL.path
            if assetPath.hasPrefix(expectedPrefix) {
                try? FileManager.default.removeItem(at: asset.fileURL)
            }
            try? FileManager.default.removeItem(
                at: directory.appendingPathComponent(Self.subtitleAssetMetadataFilename)
            )
        }
        downloadedExternalSubtitleURL = nil
        downloadedExternalSubtitleName = nil
        downloadedSubtitleMediaSourceID = nil
        downloadedExternalSubtitleAsset = nil
    }

    var preferredColorScheme: ColorScheme? {
        switch preferredAppearance {
        case "dark": return .dark
        case "light": return .light
        default: return nil
        }
    }

    var movies: [JellyfinMediaItem] { mediaItems.filter { $0.type == "Movie" } }
    var series: [JellyfinMediaItem] { mediaItems.filter { $0.type == "Series" } }

    func connect(password: String) async {
        guard !isConnecting else { return }
        isConnecting = true
        errorMessage = nil
        defer { isConnecting = false }

        do {
            let newClient = try JellyfinClient(serverURL: serverURL)
            let publicInfo = try await newClient.publicInfo()
            let auth = try await newClient.authenticate(
                username: username,
                password: password,
                deviceID: Self.deviceIdentifier
            )
            guard !auth.accessToken.isEmpty else { throw JellyfinClientError.missingToken }
            try KeychainStore.save(auth.accessToken, account: "jellyfin-access-token")
            try KeychainStore.save(serverURL, account: "jellyfin-server-url")
            self.client = newClient
            self.accessToken = auth.accessToken
            self.userID = auth.user.id
            self.serverName = publicInfo.serverName ?? "Jellyfin"
            self.serverVersion = publicInfo.serverVersion
            self.aiostreamsVersion = publicInfo.aiostreams?.version?.tag
            self.isAuthenticated = true
            await loadLibrary()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadLibrary() async {
        guard let client, let accessToken, let userID else { return }
        isLoadingLibrary = true
        libraryError = nil
        defer { isLoadingLibrary = false }
        do {
            async let items = client.libraryItems(userID: userID, token: accessToken)
            async let resume = client.continueWatching(userID: userID, token: accessToken)
            let (loadedItems, loadedResume) = try await (items, resume)
            mediaItems = loadedItems
            continueWatching = loadedResume
        } catch {
            libraryError = error.localizedDescription
        }
    }


    func loadEpisodes(for series: JellyfinMediaItem) async {
        guard let client, let accessToken, let userID else { return }
        isLoadingEpisodes = true
        libraryError = nil
        defer { isLoadingEpisodes = false }
        do {
            seriesEpisodes = try await client.seriesEpisodes(
                seriesID: series.id,
                userID: userID,
                token: accessToken
            )
        } catch {
            libraryError = error.localizedDescription
        }
    }

    func loadVersions(for item: JellyfinMediaItem) async {
        guard let client, let accessToken, let userID else { return }
        isLoadingVersions = true
        playbackError = nil
        selectedSources = []
        playbackPlaySessionID = nil
        resolvedPlaybackSource = nil
        selectedSubtitleTracks = []
        defer { isLoadingVersions = false }
        do {
            let response = try await client.playbackInfo(
                itemID: item.id,
                userID: userID,
                token: accessToken,
                fresh: true,
                skipSubtitles: true
            )
            playbackPlaySessionID = response.playSessionID
            selectedSources = response.mediaSources ?? []
            if selectedSources.isEmpty {
                playbackError = response.errorCode ?? "Servern returnerade inga spelbara versioner."
            }
        } catch {
            playbackError = error.localizedDescription
        }
    }

    func preparePlaybackSource(for item: JellyfinMediaItem, source: JellyfinMediaSource) {
        do {
            resolvedPlaybackSource = try PlaybackSourceResolver.resolve(
                itemID: item.id,
                source: source,
                playSessionID: playbackPlaySessionID,
                serverURL: serverURL
            )
            if downloadedExternalSubtitleAsset?.itemID != item.id ||
                downloadedExternalSubtitleAsset?.mediaSourceID != source.id {
                clearDownloadedSubtitleAsset()
                subtitleDownloadStatus = nil
            }
            playbackError = nil
        } catch {
            resolvedPlaybackSource = nil
            playbackError = error.localizedDescription
        }
    }

    /// Resolve the selected Jellyfin source and hand it to the shared
    /// coordinator. The concrete engine is injected by the platform player layer.
    func startPlayback(
        for item: JellyfinMediaItem,
        source: JellyfinMediaSource,
        using engine: PlaybackEngine
    ) async {
        preparePlaybackSource(for: item, source: source)
        guard let resolvedPlaybackSource else { return }
        await playbackCoordinator.start(
            item: item,
            source: source,
            resolvedSource: resolvedPlaybackSource,
            using: engine
        )
    }

    func stopPlayback(failed: Bool = false) async {
        await playbackCoordinator.stop(failed: failed)
    }

    func applicationDidBecomeActive() async {
        await playbackCoordinator.applicationDidBecomeActive()
    }

    /// Convert seconds to Jellyfin's 100-nanosecond ticks without trapping
    /// on NaN, infinity, negative values or values outside Int64's range.
    private static func playbackPositionTicks(_ position: TimeInterval) -> Int64 {
        guard position.isFinite, position > 0 else { return 0 }
        let maximumSeconds = Double(Int64.max) / 10_000_000
        return Int64(min(position, maximumSeconds) * 10_000_000)
    }

    private func playbackReportFailureDescription(_ error: Error) -> String {
        if case JellyfinClientError.httpError(let status, _) = error, status == 401 {
            return "Jellyfin avvisade uppspelningsrapporten (401). Inloggningen kan ha gått ut; anslut till servern igen när uppspelningen är avslutad."
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost, .cannotFindHost, .timedOut:
                return "Ingen kontakt med Jellyfin just nu. Uppspelningen kan fortsätta, men positionen synkroniseras inte förrän serverkontakten fungerar igen."
            default:
                break
            }
        }
        return error.localizedDescription
    }

    func reportPlaybackStarted(
        for item: JellyfinMediaItem,
        source: JellyfinMediaSource,
        playMethod: String,
        canSeek: Bool = true,
        playSessionID: String?
    ) async {
        guard let client, let accessToken else { return }
        do {
            try await client.reportPlaybackStart(
                itemID: item.id,
                mediaSourceID: source.id,
                playSessionID: playSessionID,
                playMethod: playMethod,
                canSeek: canSeek,
                token: accessToken
            )
            playbackError = nil
        } catch {
            playbackError = "Uppspelningen startade, men Jellyfin kunde inte registrera starten: \(playbackReportFailureDescription(error))"
        }
    }

    func reportPlaybackProgress(
        for item: JellyfinMediaItem,
        source: JellyfinMediaSource,
        position: TimeInterval,
        isPaused: Bool,
        playMethod: String,
        audioStreamIndex: Int? = nil,
        subtitleStreamIndex: Int? = nil,
        playSessionID: String?
    ) async {
        guard let client, let accessToken else { return }
        let ticks = Self.playbackPositionTicks(position)
        do {
            try await client.reportPlaybackProgress(
                itemID: item.id,
                mediaSourceID: source.id,
                playSessionID: playSessionID,
                positionTicks: ticks,
                isPaused: isPaused,
                playMethod: playMethod,
                audioStreamIndex: audioStreamIndex,
                subtitleStreamIndex: subtitleStreamIndex,
                token: accessToken
            )
            if playbackError?.hasPrefix("Uppspelningen fortsätter, men positionen") == true ||
                playbackError?.hasPrefix("Uppspelningen startade, men Jellyfin kunde inte registrera starten:") == true {
                // A successful progress report confirms that Jellyfin is
                // reachable and accepts this session again.
                playbackError = nil
            }
        } catch {
            // Keep playback running, but expose a recoverable sync warning.
            playbackError = "Uppspelningen fortsätter, men positionen kunde inte synkroniseras med Jellyfin: \(playbackReportFailureDescription(error))"
        }
    }

    func reportPlaybackStopped(
        for item: JellyfinMediaItem,
        source: JellyfinMediaSource,
        position: TimeInterval,
        failed: Bool = false,
        playSessionID: String?
    ) async {
        guard let client, let accessToken else { return }
        let ticks = Self.playbackPositionTicks(position)
        do {
            try await client.reportPlaybackStopped(
                itemID: item.id,
                mediaSourceID: source.id,
                playSessionID: playSessionID,
                positionTicks: ticks,
                failed: failed,
                token: accessToken
            )
        } catch {
            playbackError = "Jellyfin kunde inte registrera att uppspelningen avslutades: \(playbackReportFailureDescription(error))"
        }
    }

    func loadSubtitleTracks(for item: JellyfinMediaItem, source: JellyfinMediaSource) async {
        guard let client, let accessToken, let userID else { return }
        isLoadingSubtitles = true
        playbackError = nil
        defer { isLoadingSubtitles = false }
        do {
            let response = try await client.playbackInfo(
                itemID: item.id,
                userID: userID,
                token: accessToken,
                fresh: false,
                skipSubtitles: false,
                mediaSourceID: source.id
            )
            let matchingSource = response.mediaSources?.first { $0.id == source.id }
            selectedSubtitleTracks = matchingSource?.mediaStreams?.filter {
                $0.type?.lowercased() == "subtitle"
            } ?? []
        } catch {
            playbackError = error.localizedDescription
        }
    }


    func searchExternalSubtitles(for item: JellyfinMediaItem, language: String = "sv") async {
        isSearchingExternalSubtitles = true
        subtitleSearchError = nil
        externalSubtitleResults = []
        defer { isSearchingExternalSubtitles = false }

        let apiKey = Bundle.main.object(forInfoDictionaryKey: "OpenSubtitlesAPIKey") as? String ?? ""
        do {
            let provider = try OpenSubtitlesClient(apiKey: apiKey)
            let mediaType = item.type == "Episode" ? "episode" : "movie"
            let query = SubtitleSearchQuery(
                title: item.name,
                year: item.productionYear,
                language: language,
                mediaType: mediaType,
                imdbID: item.providerIDs?["Imdb"],
                tmdbID: item.providerIDs?["Tmdb"],
                seasonNumber: mediaType == "episode" ? item.parentIndexNumber : nil,
                episodeNumber: mediaType == "episode" ? item.indexNumber : nil
            )
            externalSubtitleResults = try await provider.search(query)
            if externalSubtitleResults.isEmpty {
                subtitleSearchError = "Inga undertexter hittades på det valda språket."
            }
        } catch OpenSubtitlesError.httpError(401) {
            // Search is available with the application key alone. If a VIP
            // session has expired, clear it and retry against the public host.
            KeychainStore.delete(account: "opensubtitles-access-token")
            KeychainStore.delete(account: "opensubtitles-api-host")
            subtitleProviderAccountStatus = "OpenSubtitles-inloggningen har gått ut. Sökningen fortsätter utan konto."
            do {
                let fallbackProvider = try OpenSubtitlesClient(apiKey: apiKey)
                externalSubtitleResults = try await fallbackProvider.search(query)
                if externalSubtitleResults.isEmpty {
                    subtitleSearchError = "Inga undertexter hittades på det valda språket."
                }
            } catch {
                subtitleSearchError = error.localizedDescription
            }
        } catch {
            subtitleSearchError = error.localizedDescription
        }
    }

    func authenticateSubtitleProvider(username: String, password: String) async {
        guard !isAuthenticatingSubtitleProvider else { return }
        isAuthenticatingSubtitleProvider = true
        subtitleProviderAccountStatus = nil
        defer { isAuthenticatingSubtitleProvider = false }

        do {
            let apiKey = Bundle.main.object(forInfoDictionaryKey: "OpenSubtitlesAPIKey") as? String ?? ""
            let provider = try OpenSubtitlesClient(apiKey: apiKey)
            let session = try await provider.login(username: username, password: password)
            try KeychainStore.save(session.token, account: "opensubtitles-access-token")
            try KeychainStore.save(session.apiHost, account: "opensubtitles-api-host")
            subtitleProviderAccountStatus = "Inloggad på OpenSubtitles. Personlig nedladdningskvot är aktiverad."
        } catch {
            subtitleProviderAccountStatus = error.localizedDescription
        }
    }

    var isSubtitleProviderAuthenticated: Bool {
        guard let token = KeychainStore.read(account: "opensubtitles-access-token") else { return false }
        return !token.isEmpty
    }

    func downloadExternalSubtitle(
        _ result: OpenSubtitleRecord,
        for item: JellyfinMediaItem
    ) async {
        guard let source = resolvedPlaybackSource, source.itemID == item.id else {
            subtitleDownloadStatus = "Välj först en version av filmen eller avsnittet."
            return
        }
        guard let file = result.attributes.files?.first else {
            subtitleDownloadStatus = "OpenSubtitles-resultatet innehåller ingen nedladdningsbar fil."
            return
        }
        guard !isDownloadingExternalSubtitle else { return }

        isDownloadingExternalSubtitle = true
        downloadingSubtitleID = result.id
        subtitleDownloadStatus = nil
        defer {
            isDownloadingExternalSubtitle = false
            downloadingSubtitleID = nil
        }

        do {
            let apiKey = Bundle.main.object(forInfoDictionaryKey: "OpenSubtitlesAPIKey") as? String ?? ""
            let token = KeychainStore.read(account: "opensubtitles-access-token")
            let apiHost = KeychainStore.read(account: "opensubtitles-api-host") ?? "api.opensubtitles.com"
            let provider = try OpenSubtitlesClient(
                apiKey: apiKey,
                authorizationToken: token,
                apiHost: apiHost
            )
            let downloaded = try await provider.download(fileID: file.fileID)
            guard !downloaded.data.isEmpty else { throw OpenSubtitlesError.invalidResponse }

            let allowedExtensions = Set(["srt", "vtt", "ass", "ssa"])
            let proposedName = URL(fileURLWithPath: downloaded.fileName).lastPathComponent
            let fileExtension = URL(fileURLWithPath: proposedName).pathExtension.lowercased()
            guard fileExtension.isEmpty || allowedExtensions.contains(fileExtension) else {
                throw OpenSubtitlesError.unsupportedSubtitleFormat
            }
            // The provider request explicitly asks for SRT. Only use that
            // default when its response omits a filename extension; never
            // relabel a known, unsupported format as SRT.
            let safeExtension = fileExtension.isEmpty ? "srt" : fileExtension
            let directory = try FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            ).appendingPathComponent("ExternalSubtitles", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

            let safeName = "\(UUID().uuidString).\(safeExtension)"
            let destination = directory.appendingPathComponent(safeName)
            try downloaded.data.write(to: destination, options: .atomic)

            let previousAsset = downloadedExternalSubtitleAsset
            let asset = ExternalSubtitleAsset(
                itemID: item.id,
                mediaSourceID: source.mediaSourceID,
                fileURL: destination,
                displayName: proposedName.isEmpty ? safeName : proposedName,
                format: safeExtension
            )
            do {
                try persistDownloadedSubtitleAsset(asset)
            } catch {
                try? FileManager.default.removeItem(at: destination)
                throw error
            }
            downloadedExternalSubtitleURL = destination
            downloadedExternalSubtitleName = asset.displayName
            downloadedSubtitleMediaSourceID = asset.mediaSourceID
            downloadedExternalSubtitleAsset = asset
            if let previousAsset, previousAsset.fileURL != asset.fileURL {
                removeManagedSubtitleFile(at: previousAsset.fileURL)
            }
            subtitleDownloadStatus = "Undertexten är nedladdad och sparad lokalt för den valda versionen."
        } catch OpenSubtitlesError.httpError(401) {
            KeychainStore.delete(account: "opensubtitles-access-token")
            KeychainStore.delete(account: "opensubtitles-api-host")
            subtitleProviderAccountStatus = "OpenSubtitles-inloggningen har gått ut. Logga in igen. Anonym nedladdning kan fortfarande vara tillgänglig."
            subtitleDownloadStatus = "Nedladdningen avbröts eftersom OpenSubtitles kräver en ny inloggning."
        } catch {
            subtitleDownloadStatus = error.localizedDescription
        }
    }

    func activateDownloadedSubtitle(using engine: PlaybackEngine, for item: JellyfinMediaItem) async {
        guard let asset = downloadedExternalSubtitleAsset,
              let source = resolvedPlaybackSource,
              asset.itemID == item.id,
              asset.itemID == source.itemID,
              asset.mediaSourceID == source.mediaSourceID,
              FileManager.default.fileExists(atPath: asset.fileURL.path) else {
            subtitleDownloadStatus = "Ingen nedladdad undertext finns för den valda versionen."
            return
        }

        do {
            try await engine.loadExternalSubtitle(asset)
            subtitleDownloadStatus = "Den externa undertexten har skickats till spelaren."
        } catch {
            subtitleDownloadStatus = "Spelaren kunde inte aktivera undertexten: \(error.localizedDescription)"
        }
    }

    func deactivateExternalSubtitle(using engine: PlaybackEngine) async {
        do {
            try await engine.disableExternalSubtitles()
            subtitleDownloadStatus = "Extern undertext är avstängd."
        } catch {
            subtitleDownloadStatus = "Spelaren kunde inte stänga av undertexten: \(error.localizedDescription)"
        }
    }

    func signOut() async {
        // Finish the active Jellyfin session while the client and token still exist.
        await playbackCoordinator.stop()

        KeychainStore.delete(account: "jellyfin-access-token")
        KeychainStore.delete(account: "jellyfin-server-url")
        client = nil
        accessToken = nil
        userID = nil
        mediaItems = []
        continueWatching = []
        seriesEpisodes = []
        selectedSources = []
        playbackPlaySessionID = nil
        resolvedPlaybackSource = nil
        selectedSubtitleTracks = []
        externalSubtitleResults = []
        clearDownloadedSubtitleAsset()
        subtitleDownloadStatus = nil
        isAuthenticated = false
        serverName = nil
        serverVersion = nil
        aiostreamsVersion = nil
    }

    private static let deviceIdentifier: String = {
        if let existing = UserDefaults.standard.string(forKey: "watchlist-player-device-id") {
            return existing
        }
        let value = UUID().uuidString
        UserDefaults.standard.set(value, forKey: "watchlist-player-device-id")
        return value
    }()
}
