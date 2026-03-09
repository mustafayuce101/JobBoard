import Foundation
import Observation

@MainActor
@Observable
final class SessionStore {
    private(set) var isAuthenticated: Bool
    private(set) var username: String?

    init() {
        isAuthenticated = Keychain.get("accessToken") != nil
        username = Keychain.get("username")
    }

    func signIn(username: String, password: String) async throws {
        let token = try await APIClient.shared.login(username: username, password: password)
        Keychain.set(token.accessToken, key: "accessToken")
        if let r = token.refreshToken { Keychain.set(r, key: "refreshToken") }
        Keychain.set(username, key: "username")
        self.username = username
        self.isAuthenticated = true
    }

    func signOut() {
        Keychain.delete("accessToken")
        Keychain.delete("refreshToken")
        Keychain.delete("username")
        username = nil
        isAuthenticated = false
    }
}
