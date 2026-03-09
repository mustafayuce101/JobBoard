using JobsMarketplace.Models;
using OrchardCore.ContentManagement;
using YesSql.Indexes;

namespace JobsMarketplace.Indexes;

public class JobPostIndex : MapIndex
{
    public string ContentItemId { get; set; }
    public double Latitude { get; set; }
    public double Longitude { get; set; }
    public int RadiusMeters { get; set; }
    public string Category { get; set; }
    public string OwnerId { get; set; }
    public bool Published { get; set; }
    public bool Latest { get; set; }
    public DateTime? CreatedUtc { get; set; }
}

public class JobPostIndexProvider : IndexProvider<ContentItem>
{
    public override void Describe(DescribeContext<ContentItem> context)
    {
        context.For<JobPostIndex>()
            .Map(contentItem =>
            {
                if (!contentItem.Latest && !contentItem.Published)
                {
                    return null;
                }

                var part = contentItem.As<JobPostPart>();
                if (part == null)
                {
                    return null;
                }

                return new JobPostIndex
                {
                    ContentItemId = contentItem.ContentItemId,
                    Latitude = part.Latitude,
                    Longitude = part.Longitude,
                    RadiusMeters = part.RadiusMeters,
                    Category = part.Category,
                    OwnerId = contentItem.Owner,
                    Published = contentItem.Published,
                    Latest = contentItem.Latest,
                    CreatedUtc = contentItem.CreatedUtc,
                };
            });
    }
}
