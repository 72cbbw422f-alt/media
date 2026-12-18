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

    enum CodingKeys: String, CodingKey {
        case version, personal, pinSignIn, configureUrl
    }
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
        try await request(path: "/System/Info/Public", method: "GET", token: nil, body: Optional<Data>.none)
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

    private func request<T: Decodable>(
        path: String,
        method: String,
        token: String?,
        body: Data?,
        deviceID: String = "watchlist-player-device"
    ) async throws -> T {
        let url = baseURL.appending(path: path)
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
