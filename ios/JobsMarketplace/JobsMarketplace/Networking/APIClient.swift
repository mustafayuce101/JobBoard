import Foundation
import CoreLocation

enum APIError: LocalizedError {
    case unauthorized
    case server(status: Int, body: String)
    case decoding(String)
    case upload(String)

    var errorDescription: String? {
        switch self {
        case .unauthorized: "Your session expired. Please sign in again."
        case .server(let s, let b): "Server error (\(s)): \(b)"
        case .decoding(let m): "Unexpected response: \(m)"
        case .upload(let m): "Upload failed: \(m)"
        }
    }
}

/// Thin HTTP client for the OrchardCore JobsMarketplace API.
/// Actor-isolated so a single URLSession + JSON coders are shared safely.
actor APIClient {
    static let shared = APIClient()

    private let baseURL = AppConfig.baseURL
    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.waitsForConnectivity = true
        session = URLSession(configuration: cfg)

        decoder = JSONDecoder()
        // Backend emits ISO-8601 with fractional seconds; accept both.
        decoder.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            let full = ISO8601DateFormatter()
            full.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let d = full.date(from: s) { return d }
            let plain = ISO8601DateFormatter()
            if let d = plain.date(from: s) { return d }
            throw DecodingError.dataCorruptedError(
                in: try dec.singleValueContainer(),
                debugDescription: "Bad date: \(s)")
        }

        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
    }

    // MARK: - Auth

    /// Resource-owner password flow against OpenIddict `/connect/token`.
    func login(username: String, password: String) async throws -> TokenResponse {
        var req = URLRequest(url: baseURL.appendingPathComponent("connect/token"))
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        var comps = URLComponents()
        comps.queryItems = [
            .init(name: "grant_type", value: "password"),
            .init(name: "client_id", value: AppConfig.oauthClientId),
            .init(name: "username", value: username),
            .init(name: "password", value: password),
        ]
        req.httpBody = comps.percentEncodedQuery?.data(using: .utf8)

        let (data, resp) = try await session.data(for: req)
        try validate(resp, data: data)
        return try decode(TokenResponse.self, from: data)
    }

    // MARK: - Jobs

    func listJobs(near coord: CLLocationCoordinate2D?, page: Int = 1, pageSize: Int = 20) async throws -> Paged<Job> {
        var query: [URLQueryItem] = [
            .init(name: "page", value: String(page)),
            .init(name: "pageSize", value: String(pageSize)),
        ]
        if let c = coord {
            query.append(.init(name: "lat", value: String(c.latitude)))
            query.append(.init(name: "lng", value: String(c.longitude)))
        }
        return try await get("api/jobs", query: query)
    }

    func job(id: String) async throws -> Job {
        try await get("api/jobs/\(id)")
    }

    func myJobs(page: Int = 1) async throws -> Paged<Job> {
        try await get("api/jobs/mine", query: [.init(name: "page", value: String(page))], auth: true)
    }

    func createJob(_ body: CreateJobRequest) async throws -> Job {
        try await post("api/jobs", body: body, auth: true)
    }

    func respond(to jobId: String, body: CreateResponseRequest) async throws -> JobResponse {
        try await post("api/jobs/\(jobId)/responses", body: body, auth: true)
    }

    func responses(for jobId: String) async throws -> [JobResponse] {
        try await get("api/jobs/\(jobId)/responses", auth: true)
    }

    /// Rate a counterparty on a job (1–5 stars). Returns the ratee's fresh aggregate.
    @discardableResult
    func rate(jobId: String, rateeUserId: String, stars: Int) async throws -> UserRating {
        try await post("api/jobs/\(jobId)/rate",
                       body: RateUserRequest(rateeUserId: rateeUserId, stars: stars),
                       auth: true)
    }

    // MARK: - Chat (demo — HTTP polling)

    /// Fetch messages newer than `since`. Pass the max message id you've seen.
    func messages(for jobId: String, since: Int64 = 0) async throws -> [ChatMessage] {
        try await get("api/jobs/\(jobId)/messages",
                      query: [.init(name: "since", value: String(since))],
                      auth: true)
    }

    @discardableResult
    func sendMessage(jobId: String, text: String) async throws -> ChatMessage {
        try await post("api/jobs/\(jobId)/messages",
                       body: SendMessageRequest(text: text),
                       auth: true)
    }

    /// Upload 1–5 JPEG/PNG blobs. Returns storage keys to feed into `createJob`.
    func uploadImages(_ images: [(filename: String, data: Data, mime: String)]) async throws -> [UploadedImage] {
        guard (1...5).contains(images.count) else {
            throw APIError.upload("Select between 1 and 5 images.")
        }

        let boundary = "----jobs-\(UUID().uuidString)"
        var req = URLRequest(url: baseURL.appendingPathComponent("api/jobs/media"))
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        if let token = Keychain.get("accessToken") {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        var body = Data()
        for img in images {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"files\"; filename=\"\(img.filename)\"\r\n".data(using: .utf8)!)
            body.append("Content-Type: \(img.mime)\r\n\r\n".data(using: .utf8)!)
            body.append(img.data)
            body.append("\r\n".data(using: .utf8)!)
        }
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)

        let (data, resp) = try await session.upload(for: req, from: body)
        try validate(resp, data: data)
        return try decode([UploadedImage].self, from: data)
    }

    // MARK: - Internals

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = [], auth: Bool = false) async throws -> T {
        var comps = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { comps.queryItems = query }
        var req = URLRequest(url: comps.url!)
        if auth { attachAuth(&req) }
        let (data, resp) = try await session.data(for: req)
        try validate(resp, data: data)
        return try decode(T.self, from: data)
    }

    private func post<B: Encodable, T: Decodable>(_ path: String, body: B, auth: Bool) async throws -> T {
        var req = URLRequest(url: baseURL.appendingPathComponent(path))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if auth { attachAuth(&req) }
        req.httpBody = try encoder.encode(body)
        let (data, resp) = try await session.data(for: req)
        try validate(resp, data: data)
        return try decode(T.self, from: data)
    }

    private func attachAuth(_ req: inout URLRequest) {
        if let token = Keychain.get("accessToken") {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
    }

    private func validate(_ resp: URLResponse, data: Data) throws {
        guard let http = resp as? HTTPURLResponse else { return }
        switch http.statusCode {
        case 200...299: return
        case 401, 403: throw APIError.unauthorized
        default:
            let body = String(data: data, encoding: .utf8) ?? ""
            throw APIError.server(status: http.statusCode, body: body)
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do { return try decoder.decode(type, from: data) }
        catch { throw APIError.decoding(String(describing: error)) }
    }
}
