using JobsMarketplace.Models;
using OrchardCore.ContentManagement;
using YesSql.Indexes;

namespace JobsMarketplace.Indexes;

public class JobResponseIndex : MapIndex
{
    public string ContentItemId { get; set; }
    public string JobContentItemId { get; set; }
    public string ResponderId { get; set; }
    public bool Published { get; set; }
    public bool Latest { get; set; }
    public DateTime? CreatedUtc { get; set; }
}

public class JobResponseIndexProvider : IndexProvider<ContentItem>
{
    public override void Describe(DescribeContext<ContentItem> context)
    {
        context.For<JobResponseIndex>()
            .Map(contentItem =>
            {
                if (!contentItem.Latest && !contentItem.Published)
                {
                    return null;
                }

                var part = contentItem.As<JobResponsePart>();
                if (part == null)
                {
                    return null;
                }

                return new JobResponseIndex
                {
                    ContentItemId = contentItem.ContentItemId,
                    JobContentItemId = part.JobContentItemId,
                    ResponderId = contentItem.Owner,
                    Published = contentItem.Published,
                    Latest = contentItem.Latest,
                    CreatedUtc = contentItem.CreatedUtc,
                };
            });
    }
}
