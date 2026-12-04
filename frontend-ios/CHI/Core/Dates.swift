import Foundation

/// Timestamps exchanged with the API (ISO 8601).
enum APIDate {
    private static let withFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func parse(_ raw: String) -> Date? {
        if let date = withFraction.date(from: raw) ?? plain.date(from: raw) {
            return date
        }
        var s = raw
        // The backend (Pydantic) sends microseconds, e.g. "2026-01-02T03:04:05.123456+00:00";
        // ISO8601DateFormatter only reliably reads milliseconds, so trim to three digits.
        if let dot = s.firstIndex(of: ".") {
            let start = s.index(after: dot)
            let end = s[start...].firstIndex(where: { !$0.isNumber }) ?? s.endIndex
            let millis = String(s[start..<end].prefix(3)).padding(toLength: 3, withPad: "0", startingAt: 0)
            s = String(s[..<start]) + millis + String(s[end...])
        }
        // A timestamp without an offset is UTC.
        if !hasOffset(s) {
            s += "Z"
        }
        return withFraction.date(from: s) ?? plain.date(from: s)
    }

    static func string(from date: Date) -> String {
        withFraction.string(from: date)
    }

    private static func hasOffset(_ s: String) -> Bool {
        if s.hasSuffix("Z") || s.hasSuffix("z") { return true }
        guard let t = s.firstIndex(of: "T") else { return false }
        let time = s[t...]
        return time.contains("+") || time.contains("-")
    }
}

/// Cat birthdays: plain calendar dates (`YYYY-MM-DD`).
enum BirthdayFormat {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func date(from string: String) -> Date? {
        formatter.date(from: string)
    }

    static func string(from date: Date) -> String {
        formatter.string(from: date)
    }

    static func display(_ string: String) -> String {
        date(from: string)?.formatted(date: .abbreviated, time: .omitted) ?? string
    }
}
