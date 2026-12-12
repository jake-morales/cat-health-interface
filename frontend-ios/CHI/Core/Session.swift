import Foundation
import Observation
import Security

/// The signed-in user and the backend they talk to. The token lives in the Keychain; the server
/// address and selected cat in UserDefaults.
@MainActor
@Observable
final class Session {
    static let defaultServer = "https://api.mychi.online"

    private(set) var token: String?
    private(set) var userId: String?

    /// Base URL of the backend, e.g. "https://api.mychi.online" or "http://192.168.1.20:8000".
    var server: String {
        didSet { UserDefaults.standard.set(server, forKey: Keys.server) }
    }

    var isLoggedIn: Bool { token != nil }

    init() {
        server = UserDefaults.standard.string(forKey: Keys.server) ?? Self.defaultServer
        token = Keychain.read(Keys.token)
        userId = UserDefaults.standard.string(forKey: Keys.userId)
    }

    var serverURL: URL? {
        let trimmed = server.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed),
              components.scheme == "http" || components.scheme == "https",
              components.host?.isEmpty == false
        else { return nil }
        while components.path.hasSuffix("/") { components.path.removeLast() }
        return components.url
    }

    func signIn(_ auth: AuthResponse) {
        token = auth.accessToken
        userId = auth.userId
        Keychain.write(auth.accessToken, for: Keys.token)
        UserDefaults.standard.set(auth.userId, forKey: Keys.userId)
    }

    func signOut() {
        token = nil
        userId = nil
        Keychain.delete(Keys.token)
        UserDefaults.standard.removeObject(forKey: Keys.userId)
        UserDefaults.standard.removeObject(forKey: CatStore.selectedCatKey)
        ImageCache.shared.removeAll()
    }

    private enum Keys {
        static let token = "access_token"
        static let userId = "user_id"
        static let server = "server_url"
    }
}

/// Minimal generic-password Keychain wrapper for the access token.
enum Keychain {
    private static let service = Bundle.main.bundleIdentifier ?? "CHI"

    static func read(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func write(_ value: String, for account: String) {
        delete(account)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    static func delete(_ account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
