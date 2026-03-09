using Microsoft.AspNetCore.Mvc.ModelBinding;

namespace JobsMarketplace.ViewModels;

public class JobPostPartViewModel
{
    public string Description { get; set; }
    public string Category { get; set; }
    public decimal PriceAmount { get; set; }
    public string PriceCurrency { get; set; }
    public double Latitude { get; set; }
    public double Longitude { get; set; }
    public int RadiusMeters { get; set; }

    /// <summary>Comma-separated list of image keys (admin convenience).</summary>
    public string ImageKeysCsv { get; set; }

    [BindNever]
    public IReadOnlyList<string> ImageUrls { get; set; } = [];
}
