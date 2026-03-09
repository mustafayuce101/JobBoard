import Foundation
import CoreLocation

// ----------------------------------------------------------------------------
// Wire DTOs. Mirror the shapes emitted by JobsApiController on the backend.
// The backend serialises camelCase, so property names here match directly.
// ----------------------------------------------------------------------------

struct Job: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let description: String?
    let category: String?
    let priceAmount: Decimal
    let priceCurrency: String
    let latitude: Double
    let longitude: Double
    let radiusMeters: Int
    let imageKeys: [String]
    let imageUrls: [String]
    let ownerId: String?
    let createdUtc: Date?
    let distanceMeters: Double?
    let ownerRating: UserRating?

    var coordinate: CLLocationCoordinate2D {
        .init(latitude: latitude, longitude: longitude)
    }

    var formattedPrice: String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = priceCurrency
        return f.string(from: priceAmount as NSDecimalNumber) ?? "\(priceCurrency) \(priceAmount)"
    }

    var formattedDistance: String? {
        guard let d = distanceMeters else { return nil }
        if d < 1000 { return "\(Int(d)) m away" }
        return String(format: "%.1f km away", d / 1000)
    }
}

struct Paged<T: Decodable>: Decodable {
    let items: [T]
    let page: Int
    let pageSize: Int
    let totalCount: Int
    let hasMore: Bool
}

struct CreateJobRequest: Encodable {
    var title: String
    var description: String
    var category: String
    var priceAmount: Decimal
    var priceCurrency: String = "USD"
    var latitude: Double
    var longitude: Double
    var radiusMeters: Int
    var imageKeys: [String]
}

struct CreateResponseRequest: Encodable {
    var message: String
    var offeredPrice: Decimal?
}

struct JobResponse: Decodable, Identifiable, Hashable {
    let id: String
    let jobId: String
    let message: String
    let offeredPrice: Decimal?
    let responderId: String?
    let createdUtc: Date?
    let responderRating: UserRating?
}

/// Aggregate score for a user. `nil` on the parent DTO means no ratings yet.
struct UserRating: Decodable, Hashable {
    let average: Double
    let count: Int

    var formatted: String {
        String(format: "%.1f", average)
    }
}

struct RateUserRequest: Encodable {
    let rateeUserId: String
    let stars: Int
}

struct UploadedImage: Decodable, Hashable {
    let key: String
    let url: String
}

// --- Chat ------------------------------------------------------------------

struct ChatMessage: Decodable, Identifiable, Hashable {
    let id: Int64          // monotonic cursor — backend doc PK
    let jobId: String
    let senderId: String
    let text: String
    let sentUtc: Date
    let isMine: Bool       // server compares senderId to the bearer token's sub
}

struct SendMessageRequest: Encodable {
    let text: String
}

// OAuth token response from OpenIddict /connect/token
struct TokenResponse: Decodable {
    let accessToken: String
    let tokenType: String
    let expiresIn: Int
    let refreshToken: String?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case refreshToken = "refresh_token"
    }
}
