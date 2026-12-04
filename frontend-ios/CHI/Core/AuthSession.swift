import Foundation
import Observation

/// The logged-in user. The token lives in the Keychain; the user id and selected cat in UserDefaults.
@MainActor
@Observable
final class AuthSession {
    private static let tokenKey = "access_token"
    private static let userIdKey = "user_id"

    private(set) var token: String?
    private(set) var userId: String?

    var isLoggedIn: Bool { token != nil }

    init() {
        token = Keychain.read(Self.tokenKey)
        userId = UserDefaults.standard.string(forKey: Self.userIdKey)
    }

    func signIn(token: String, userId: String) {
        Keychain.write(token, for: Self.tokenKey)
        UserDefaults.standard.set(userId, forKey: Self.userIdKey)
        self.userId = userId
        self.token = token
    }

    func signOut() {
        Keychain.delete(Self.tokenKey)
        UserDefaults.standard.removeObject(forKey: Self.userIdKey)
        CatStore.clearPersistedSelection()
        userId = nil
        token = nil
    }
}
