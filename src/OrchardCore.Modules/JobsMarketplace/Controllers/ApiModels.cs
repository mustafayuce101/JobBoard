namespace JobsMarketplace.Controllers;

// ----------------------------------------------------------------------------
// Wire DTOs. Keep these flat and stable — they are the iOS contract.
// All responses are camelCase (default ASP.NET JSON policy).
// ----------------------------------------------------------------------------

public sealed class JobDto
{
    public string Id { get; set; }
    public string Title { get; set; }
    public string Description { get; set; }
    public string Category { get; set; }
    public decimal PriceAmount { get; set; }
    public string PriceCurrency { get; set; }
    public double Latitude { get; set; }
    public double Longitude { get; set; }
    public int RadiusMeters { get; set; }

    /// <summary>Storage keys — opaque.</summary>
    public IReadOnlyList<string> ImageKeys { get; set; } = [];

    /// <summary>Publicly fetchable URLs derived from ImageKeys.</summary>
    public IReadOnlyList<string> ImageUrls { get; set; } = [];

    public string OwnerId { get; set; }
    public DateTime? CreatedUtc { get; set; }

    /// <summary>Meters from the caller's supplied location. Null when no location was supplied.</summary>
    public double? DistanceMeters { get; set; }

    /// <summary>Aggregate rating of the job's owner across all ratings they've received. Null = no ratings yet.</summary>
    public UserRatingSummaryDto OwnerRating { get; set; }
}

public sealed class UserRatingSummaryDto
{
    public double Average { get; set; }
    public int Count { get; set; }
}

public sealed class PagedResult<T>
{
    public IReadOnlyList<T> Items { get; set; } = [];
    public int Page { get; set; }
    public int PageSize { get; set; }
    public int TotalCount { get; set; }
    public bool HasMore { get; set; }
}

public sealed class CreateJobRequest
{
    public string Title { get; set; }
    public string Description { get; set; }
    public string Category { get; set; }
    public decimal PriceAmount { get; set; }
    public string PriceCurrency { get; set; } = "USD";
    public double Latitude { get; set; }
    public double Longitude { get; set; }
    public int RadiusMeters { get; set; } = 5000;

    /// <summary>Keys returned earlier by POST /api/jobs/media. Max 5.</summary>
    public List<string> ImageKeys { get; set; } = [];
}

public sealed class CreateResponseRequest
{
    public string Message { get; set; }
    public decimal? OfferedPrice { get; set; }
}

public sealed class JobResponseDto
{
    public string Id { get; set; }
    public string JobId { get; set; }
    public string Message { get; set; }
    public decimal? OfferedPrice { get; set; }
    public string ResponderId { get; set; }
    public DateTime? CreatedUtc { get; set; }

    /// <summary>Aggregate rating of the responder. Null = no ratings yet.</summary>
    public UserRatingSummaryDto ResponderRating { get; set; }
}

public sealed class RateUserRequest
{
    public string RateeUserId { get; set; }

    /// <summary>1..5.</summary>
    public int Stars { get; set; }
}

public sealed class UploadedImageDto
{
    public string Key { get; set; }
    public string Url { get; set; }
}

// --- Chat ------------------------------------------------------------------

public sealed class JobMessageDto
{
    /// <summary>Monotonic cursor — client passes the max id back as ?since=.</summary>
    public long Id { get; set; }
    public string JobId { get; set; }
    public string SenderId { get; set; }
    public string Text { get; set; }
    public DateTime SentUtc { get; set; }

    /// <summary>True when SenderId == caller. Saves the client a local-user-id lookup.</summary>
    public bool IsMine { get; set; }
}

public sealed class SendMessageRequest
{
    public string Text { get; set; }
}
