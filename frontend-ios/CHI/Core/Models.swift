import Foundation

struct Cat: Decodable, Identifiable, Hashable {
    let id: String
    var name: String
    var breed: String?
    var age: Int?
    /// `YYYY-MM-DD`, as the API sends it.
    var birthday: String?
}

struct Poop: Decodable, Identifiable, Hashable {
    let id: String
    let catId: String
    /// The timestamp exactly as the API sent it; echoed back unchanged on edits.
    let timestamp: String
    let hardness: Int
    /// `timestamp` parsed, or nil if it could not be read.
    let date: Date?

    private enum CodingKeys: String, CodingKey {
        case id, timestamp, hardness
        case catId = "cat_id"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        catId = try c.decode(String.self, forKey: .catId)
        timestamp = try c.decode(String.self, forKey: .timestamp)
        hardness = try c.decode(Int.self, forKey: .hardness)
        date = APIDate.parse(timestamp)
    }

    var displayTimestamp: String {
        date?.formatted(date: .abbreviated, time: .shortened) ?? timestamp
    }
}

extension Array where Element == Poop {
    func sortedNewestFirst() -> [Poop] {
        sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }
}

struct AuthResponse: Decodable {
    let accessToken: String
    let userId: String

    private enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case userId = "user_id"
    }
}

// MARK: - Request bodies

struct CredentialsPayload: Encodable {
    let username: String
    let password: String
}

struct NewPoopPayload: Encodable {
    let catId: String
    let timestamp: String
    let hardness: Int

    private enum CodingKeys: String, CodingKey {
        case timestamp, hardness
        case catId = "cat_id"
    }
}

struct PoopUpdatePayload: Encodable {
    let timestamp: String
    let hardness: Int
}

struct CatPayload: Encodable {
    let name: String
    let breed: String?
    let age: Int?
    let birthday: String?

    private enum CodingKeys: String, CodingKey {
        case name, breed, age, birthday
    }

    // Empty fields are sent as explicit nulls, so clearing one in the editor clears it on the server.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        if let breed { try c.encode(breed, forKey: .breed) } else { try c.encodeNil(forKey: .breed) }
        if let age { try c.encode(age, forKey: .age) } else { try c.encodeNil(forKey: .age) }
        if let birthday { try c.encode(birthday, forKey: .birthday) } else { try c.encodeNil(forKey: .birthday) }
    }
}
