import SwiftUI

@MainActor
final class AppState: ObservableObject {
    @Published var serverURL = ""
    @Published var username = ""
    @Published var isConnecting = false
    @Published var isAuthenticated = false
    @Published var serverName: String?
    @Published var serverVersion: String?
    @Published var aiostreamsVersion: String?
    @Published var errorMessage: String?
    @Published var preferredAppearance = "system"

    private var accessToken: String?
    private var userID: String?

    var preferredColorScheme: ColorScheme? {
        switch preferredAppearance {
        case "dark": return .dark
        case "light": return .light
        default: return nil
        }
    }

    func connect(password: String) async {
        guard !isConnecting else { return }
        isConnecting = true
        errorMessage = nil
        defer { isConnecting = false }

        do {
            let client = try JellyfinClient(serverURL: serverURL)
            let publicInfo = try await client.publicInfo()
            let auth = try await client.authenticate(
                username: username,
                password: password,
                deviceID: Self.deviceIdentifier
            )
            guard !auth.accessToken.isEmpty else { throw JellyfinClientError.missingToken }
            try KeychainStore.save(auth.accessToken, account: "jellyfin-access-token")
            try KeychainStore.save(serverURL, account: "jellyfin-server-url")
            self.accessToken = auth.accessToken
            self.userID = auth.user.id
            self.serverName = publicInfo.serverName ?? "Jellyfin"
            self.serverVersion = publicInfo.serverVersion
            self.aiostreamsVersion = publicInfo.aiostreams?.version?.tag
            self.isAuthenticated = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signOut() {
        KeychainStore.delete(account: "jellyfin-access-token")
        KeychainStore.delete(account: "jellyfin-server-url")
        accessToken = nil
        userID = nil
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
