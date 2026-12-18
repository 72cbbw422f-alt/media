import SwiftUI

@MainActor
final class AppState: ObservableObject {
    @Published var serverURL = ""
    @Published var username = ""
    @Published var isConnecting = false
    @Published var isAuthenticated = false
    @Published var isLoadingLibrary = false
    @Published var serverName: String?
    @Published var serverVersion: String?
    @Published var aiostreamsVersion: String?
    @Published var errorMessage: String?
    @Published var libraryError: String?
    @Published var mediaItems: [JellyfinMediaItem] = []
    @Published var continueWatching: [JellyfinMediaItem] = []
    @Published var preferredAppearance = "system"

    private var accessToken: String?
    private var userID: String?
    private var client: JellyfinClient?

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

    func signOut() {
        KeychainStore.delete(account: "jellyfin-access-token")
        KeychainStore.delete(account: "jellyfin-server-url")
        client = nil
        accessToken = nil
        userID = nil
        mediaItems = []
        continueWatching = []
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
