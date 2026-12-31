import Foundation
import Observation
import Security

/// Which backend the app talks to. Each one remembers its own address.
enum ServerEnvironment: String, CaseIterable {
    case production, dev

    var label: String {
        switch self {
        case .production: "Production"
        case .dev: "Dev"
        }
    }
}

/// The signed-in user and the backend they talk to. The token lives in the Keychain; the server
/// addresses and selected cat in UserDefaults.
@MainActor
@Observable
final class Session {
    static let defaultServer = "https://api.mychi.online"

    private(set) var token: String?
    private(set) var userId: String?

    var environment: ServerEnvironment {
        didSet { UserDefaults.standard.set(environment.rawValue, forKey: Keys.environment) }
    }

    private var productionServer: String {
        didSet { UserDefaults.standard.set(productionServer, forKey: Keys.productionServer) }
    }

    private var devServer: String {
        didSet { UserDefaults.standard.set(devServer, forKey: Keys.devServer) }
    }

    /// Base URL of the selected environment's backend, e.g. "https://api.mychi.online" or
    /// "http://192.168.1.20:8000". Setting it leaves the other environment's address alone.
    var server: String {
        get {
            switch environment {
            case .production: productionServer
            case .dev: devServer
            }
        }
        set {
            switch environment {
            case .production: productionServer = newValue
            case .dev: devServer = newValue
            }
        }
    }

    var isLoggedIn: Bool { token != nil }

    /// When the token expires, read from its JWT payload (`exp`).
    var tokenExpiry: Date? {
        guard let parts = token?.split(separator: "."), parts.count == 3 else { return nil }
        // JWTs use unpadded base64url, which Data(base64Encoded:) doesn't accept.
        var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard let data = Data(base64Encoded: payload),
              let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let exp = claims["exp"] as? Double
        else { return nil }
        return Date(timeIntervalSince1970: exp)
    }

    init() {
        Self.migrateSingleServer()
        let defaults = UserDefaults.standard
        environment = defaults.string(forKey: Keys.environment).flatMap(ServerEnvironment.init) ?? .production
        productionServer = defaults.string(forKey: Keys.productionServer) ?? Self.defaultServer
        devServer = defaults.string(forKey: Keys.devServer) ?? ""
        token = Keychain.read(Keys.token)
        userId = UserDefaults.standard.string(forKey: Keys.userId)
    }

    /// Older versions stored one address for everything. A custom one becomes the dev address and
    /// stays selected, so the app keeps talking to the same server.
    private static func migrateSingleServer() {
        let defaults = UserDefaults.standard
        guard let old = defaults.string(forKey: Keys.legacyServer) else { return }
        if defaults.string(forKey: Keys.environment) == nil, old != defaultServer {
            defaults.set(old, forKey: Keys.devServer)
            defaults.set(ServerEnvironment.dev.rawValue, forKey: Keys.environment)
        }
        defaults.removeObject(forKey: Keys.legacyServer)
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
        static let environment = "server_environment"
        static let productionServer = "server_url_production"
        static let devServer = "server_url_dev"
        static let legacyServer = "server_url"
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
