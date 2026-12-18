import Foundation

struct JellyfinItemsResponse: Decodable {
    let items: [JellyfinMediaItem]
    let totalRecordCount: Int?

    enum CodingKeys: String, CodingKey {
        case items = "Items"
        case totalRecordCount = "TotalRecordCount"
    }
}

struct JellyfinMediaItem: Decodable, Identifiable {
    let id: String
    let name: String
    let type: String?
    let overview: String?
    let productionYear: Int?
    let parentIndexNumber: Int?
    let indexNumber: Int?
    let runTimeTicks: Int?
    let genres: [String]?
    let providerIDs: [String: String]?
    let imageTags: [String: String]?
    let userData: JellyfinUserData?

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
        case type = "Type"
        case overview = "Overview"
        case productionYear = "ProductionYear"
        case parentIndexNumber = "ParentIndexNumber"
        case indexNumber = "IndexNumber"
        case runTimeTicks = "RunTimeTicks"
        case genres = "Genres"
        case providerIDs = "ProviderIds"
        case imageTags = "ImageTags"
        case userData = "UserData"
    }

    var runtimeText: String? {
        guard let runTimeTicks, runTimeTicks > 0 else { return nil }
        let minutes = runTimeTicks / 10_000_000 / 60
        let hours = minutes / 60
        let remainder = minutes % 60
        return hours > 0 ? "\(hours) h \(remainder) min" : "\(minutes) min"
    }
}

struct JellyfinUserData: Decodable {
    let played: Bool?
    let playbackPositionTicks: Int64?
    let isFavorite: Bool?

    enum CodingKeys: String, CodingKey {
        case played = "Played"
        case playbackPositionTicks = "PlaybackPositionTicks"
        case isFavorite = "IsFavorite"
    }
}
