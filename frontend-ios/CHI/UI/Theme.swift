import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

/// The palette from the Expo app (Tailwind indigo/gray).
enum Theme {
    static let primary = Color(hex: 0x4F46E5)
    static let primaryDark = Color(hex: 0x4338CA)
    static let primarySoft = Color(hex: 0xEEF2FF)
    static let primaryTint = Color(hex: 0xE0E7FF)
    static let primaryBorder = Color(hex: 0xC7D2FE)

    static let background = Color(hex: 0xF9FAFB)
    static let surface = Color.white
    static let border = Color(hex: 0xE5E7EB)
    static let divider = Color(hex: 0xF3F4F6)
    static let inputBorder = Color(hex: 0xD1D5DB)

    static let textPrimary = Color(hex: 0x111827)
    static let textSecondary = Color(hex: 0x374151)
    static let textMuted = Color(hex: 0x6B7280)
    static let textFaint = Color(hex: 0x9CA3AF)
    static let iconFaint = Color(hex: 0xD1D5DB)

    static let error = Color(hex: 0xDC2626)
    static let danger = Color(hex: 0xEF4444)
    static let poop = Color(hex: 0x8B5CF6)
}

/// Bristol-style stool scale used by the poop log.
struct Hardness: Identifiable {
    let value: Int
    let name: String
    let color: Color

    var id: Int { value }
    var label: String { "\(value) – \(name)" }

    static let all: [Hardness] = [
        Hardness(value: 1, name: "Separate hard lumps", color: Color(hex: 0x6366F1)),
        Hardness(value: 2, name: "Lumpy sausage", color: Color(hex: 0x8B5CF6)),
        Hardness(value: 3, name: "Cracked sausage", color: Color(hex: 0xEC4899)),
        Hardness(value: 4, name: "Smooth sausage", color: Color(hex: 0xF97316)),
        Hardness(value: 5, name: "Soft blobs", color: Color(hex: 0xEAB308)),
        Hardness(value: 6, name: "Mushy", color: Color(hex: 0x22C55E)),
        Hardness(value: 7, name: "Watery", color: Color(hex: 0x06B6D4)),
    ]

    static func of(_ value: Int) -> Hardness? {
        all.first { $0.value == value }
    }
}
