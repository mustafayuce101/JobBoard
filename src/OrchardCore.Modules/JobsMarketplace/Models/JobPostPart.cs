using OrchardCore.ContentManagement;

namespace JobsMarketplace.Models;

/// <summary>
/// Core job post data. Attached to the "JobPost" content type.
/// Title is provided by the standard TitlePart on the same content item.
/// </summary>
public class JobPostPart : ContentPart
{
    public string Description { get; set; }

    public string Category { get; set; }

    public decimal PriceAmount { get; set; }

    public string PriceCurrency { get; set; } = "USD";

    public double Latitude { get; set; }

    public double Longitude { get; set; }

    /// <summary>
    /// Jobs are only surfaced to users within this radius (meters).
    /// </summary>
    public int RadiusMeters { get; set; } = 5000;

    /// <summary>
    /// Storage keys of uploaded photos (1-5). Persisted; URLs are derived
    /// at read-time via IMediaFileStore so the underlying store (local / S3)
    /// can change without migrating content.
    /// </summary>
    public List<string> ImageKeys { get; set; } = [];
}
