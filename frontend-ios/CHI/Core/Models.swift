import SwiftUI

/// Square area of a cat's profile photo shown in its avatar, as percentages (0–100) of the
/// stored (upright) image's width/height. Chosen in `PhotoCropView`.
struct PhotoCrop: Codable, Hashable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
}

struct Cat: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var breed: String?
    var age: Int?
    /// "YYYY-MM-DD"
    var birthday: String?
    var photoId: String?
    var photoCrop: PhotoCrop?

    enum CodingKeys: String, CodingKey {
        case id, name, breed, age, birthday
        case photoId = "photo_id"
        case photoCrop = "photo_crop"
    }

    var initial: String { name.first.map { String($0).uppercased() } ?? "?" }

    var birthdayDate: Date? { birthday.flatMap(DateCoding.parseDay) }

    var details: String {
        var parts: [String] = []
        if let breed, !breed.isEmpty { parts.append(breed) }
        if let age { parts.append("\(age) yr\(age == 1 ? "" : "s")") }
        if let date = birthdayDate {
            parts.append("b. \(date.formatted(date: .abbreviated, time: .omitted))")
        }
        return parts.joined(separator: " · ")
    }
}

struct Poop: Codable, Identifiable, Hashable {
    let id: String
    var catId: String
    var timestamp: Date
    var hardness: Int
    var notes: String?
    var photoIds: [String]

    enum CodingKeys: String, CodingKey {
        case id, timestamp, hardness, notes
        case catId = "cat_id"
        case photoIds = "photo_ids"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        catId = try c.decode(String.self, forKey: .catId)
        timestamp = try c.decode(Date.self, forKey: .timestamp)
        hardness = try c.decode(Int.self, forKey: .hardness)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        photoIds = try c.decodeIfPresent([String].self, forKey: .photoIds) ?? []
    }
}

struct Vomit: Decodable, Identifiable, Hashable {
    let id: String
    var catId: String
    var timestamp: Date
    var notes: String?
    var photoIds: [String]

    enum CodingKeys: String, CodingKey {
        case id, timestamp, notes
        case catId = "cat_id"
        case photoIds = "photo_ids"
    }
}

/// A medication a cat takes daily or every few days, as its parents typed it in.
struct Medication: Decodable, Identifiable, Hashable {
    let id: String
    var catId: String
    var name: String
    /// The usual amount per dose.
    var dosage: Double
    var unit: String
    /// False once the cat has stopped taking it; its doses are kept.
    var active: Bool
    /// How many days apart doses are due: 1 is daily, 14 every 2 weeks.
    var everyDays: Int
    /// "YYYY-MM-DD", the first day it's due; nil when daily. A late dose doesn't move the schedule.
    var startsOn: String?

    /// Whether a dose is due on that day ("YYYY-MM-DD"), where the viewer is.
    func isDue(on day: String) -> Bool {
        guard active else { return false }
        guard everyDays > 1 else { return true }
        guard let startsOn, let start = DateCoding.parseDay(startsOn), let date = DateCoding.parseDay(day),
              let days = Calendar.current.dateComponents([.day], from: start, to: date).day
        else { return false }
        return days >= 0 && days % everyDays == 0
    }

    /// e.g. "Daily", "Every 2 weeks", "Every 3 days"
    var scheduleText: String {
        switch everyDays {
        case 1: "Daily"
        case 7: "Weekly"
        case let days where days % 7 == 0: "Every \(days / 7) weeks"
        case let days: "Every \(days) days"
        }
    }

    /// e.g. "Prednisone 5 mg"
    var label: String { "\(name) \(dosageText)" }

    var dosageText: String { Dosage.text(dosage, unit: unit) }

    enum CodingKeys: String, CodingKey {
        case id, name, dosage, unit, active
        case catId = "cat_id"
        case everyDays = "every_days"
        case startsOn = "starts_on"
    }
}

/// One time a medication was given.
struct MedicationDose: Decodable, Identifiable, Hashable {
    let id: String
    var catId: String
    var medicationId: String
    var timestamp: Date
    /// The amount given, which may differ from the medication's usual dosage.
    var dosage: Double
    var unit: String
    var notes: String?

    var dosageText: String { Dosage.text(dosage, unit: unit) }

    enum CodingKeys: String, CodingKey {
        case id, timestamp, dosage, unit, notes
        case catId = "cat_id"
        case medicationId = "medication_id"
    }
}

/// Showing and typing dosage amounts.
enum Dosage {
    /// The only unit supported for now.
    static let unit = "mg"
    static let maximum = 10_000.0

    /// e.g. "2.5 mg"
    static func text(_ amount: Double, unit: String) -> String { "\(number(amount)) \(unit)" }

    /// The amount as it would be typed, e.g. "2.5" (or "2,5", depending on the region).
    static func number(_ amount: Double) -> String {
        amount.formatted(.number.precision(.fractionLength(0...4)).grouping(.never))
    }

    /// The typed amount, or nil if it isn't a number the server accepts.
    static func parse(_ text: String) -> Double? {
        let separator = Locale.current.decimalSeparator ?? "."
        var plain = ""
        for character in text.trimmingCharacters(in: .whitespaces) {
            if let digit = character.wholeNumberValue, (0...9).contains(digit) {
                plain += String(digit)
            } else if String(character) == separator {
                plain += "."
            } else {
                return nil
            }
        }
        guard let amount = Double(plain), amount > 0, amount <= maximum else { return nil }
        return amount
    }
}

/// A parent who manages a cat. All of a cat's parents have the same access.
struct CatMember: Decodable, Identifiable, Hashable {
    let userId: String
    let email: String

    var id: String { userId }

    enum CodingKeys: String, CodingKey {
        case email
        case userId = "user_id"
    }
}

/// An invite for someone to manage a cat, as the cat's parents see it. Accepted invites are
/// removed and the person becomes a member.
struct SentInvite: Decodable, Identifiable, Hashable {
    enum Status: String, Decodable {
        case pending, declined
    }

    let id: String
    let email: String
    let status: Status
    /// The inviting parent's email; nil if that account no longer exists.
    let invitedBy: String?
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, email, status
        case invitedBy = "invited_by"
        case createdAt = "created_at"
    }
}

/// An invite addressed to the signed-in user.
struct ReceivedInvite: Decodable, Identifiable, Hashable {
    let id: String
    let catId: String
    let catName: String
    /// The inviting parent's email; nil if that account no longer exists.
    let invitedBy: String?
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case catId = "cat_id"
        case catName = "cat_name"
        case invitedBy = "invited_by"
        case createdAt = "created_at"
    }
}

struct AuthResponse: Decodable {
    let accessToken: String
    let userId: String

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case userId = "user_id"
    }
}

/// Body for creating or updating a cat. Every field is always sent (nil as JSON null), so an
/// update can clear breed, age or birthday.
struct CatInput: Encodable {
    var name: String
    var breed: String?
    var age: Int?
    var birthday: String?

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(breed, forKey: .breed)
        try c.encode(age, forKey: .age)
        try c.encode(birthday, forKey: .birthday)
    }

    enum CodingKeys: String, CodingKey { case name, breed, age, birthday }
}

/// Bristol-style stool hardness scale used by the backend (1–7).
enum Hardness: Int, CaseIterable, Identifiable {
    case hardLumps = 1, lumpySausage, crackedSausage, smoothSausage, softBlobs, mushy, watery

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .hardLumps: "Separate hard lumps"
        case .lumpySausage: "Lumpy sausage"
        case .crackedSausage: "Cracked sausage"
        case .smoothSausage: "Smooth sausage"
        case .softBlobs: "Soft blobs"
        case .mushy: "Mushy"
        case .watery: "Watery"
        }
    }

    var label: String { "\(rawValue) – \(name)" }

    var color: Color {
        switch self {
        case .hardLumps: Color(hex: 0x6366F1)
        case .lumpySausage: Color(hex: 0x8B5CF6)
        case .crackedSausage: Color(hex: 0xEC4899)
        case .smoothSausage: Color(hex: 0xF97316)
        case .softBlobs: Color(hex: 0xEAB308)
        case .mushy: Color(hex: 0x22C55E)
        case .watery: Color(hex: 0x06B6D4)
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

enum DateCoding {
    /// Parses the backend's ISO 8601 timestamps, e.g. "2026-12-03T14:05:09.123456Z" or
    /// "2026-12-03T14:05:09+00:00". Fractional seconds are optional and may have any precision.
    static func parseTimestamp(_ string: String) -> Date? {
        var s = string
        // ISO8601DateFormatter only understands up to millisecond precision: trim the rest.
        if let dot = s.firstIndex(of: ".") {
            let digitsEnd = s[s.index(after: dot)...].firstIndex(where: { !$0.isNumber }) ?? s.endIndex
            let digits = s[s.index(after: dot)..<digitsEnd]
            s.replaceSubrange(dot..<digitsEnd, with: "." + digits.prefix(3).padding(toLength: 3, withPad: "0", startingAt: 0))
        }
        // A timestamp without a zone is UTC.
        if !(s.hasSuffix("Z") || s.range(of: #"[+-]\d{2}:?\d{2}$"#, options: .regularExpression) != nil) {
            s += "Z"
        }
        return fractional.date(from: s) ?? whole.date(from: s)
    }

    static func formatTimestamp(_ date: Date) -> String { fractional.string(from: date) }

    static func parseDay(_ string: String) -> Date? { day.date(from: string) }

    static func formatDay(_ date: Date) -> String { day.string(from: date) }

    private static let fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let whole: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// Calendar dates (birthdays) are wall-clock days, so they're handled in the device's time zone.
    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
}
