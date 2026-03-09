using OrchardCore.ContentManagement;

namespace JobsMarketplace.Models;

/// <summary>
/// A user's response/offer to a job post. Attached to the "JobResponse" content type.
/// Owner of the ContentItem is the responder.
/// </summary>
public class JobResponsePart : ContentPart
{
    public string JobContentItemId { get; set; }

    public string Message { get; set; }

    public decimal? OfferedPrice { get; set; }
}
