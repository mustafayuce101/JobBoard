import Foundation

/// Single place to tweak environment. For the simulator talking to your Mac,
/// use `http://localhost:5000`. For a physical device, replace with your
/// Mac's LAN IP (e.g. `http://192.168.1.23:5000`).
enum AppConfig {
    static let baseURL = URL(string: "http://localhost:5050")!

    /// OpenID client registered by the setup recipe (public client, password flow).
    static let oauthClientId = "jobs-ios"

    /// Default radius (meters) when creating a job.
    static let defaultRadiusMeters = 5000
}
