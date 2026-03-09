using JobsMarketplace.Models;
using YesSql.Indexes;

namespace JobsMarketplace.Indexes;

public class UserRatingIndex : MapIndex
{
    public string RaterUserId { get; set; }
    public string RateeUserId { get; set; }
    public string JobContentItemId { get; set; }
    public int Stars { get; set; }
    public DateTime CreatedUtc { get; set; }
}

public class UserRatingIndexProvider : IndexProvider<UserRating>
{
    public override void Describe(DescribeContext<UserRating> context)
    {
        context.For<UserRatingIndex>()
            .Map(r => new UserRatingIndex
            {
                RaterUserId = r.RaterUserId,
                RateeUserId = r.RateeUserId,
                JobContentItemId = r.JobContentItemId,
                Stars = r.Stars,
                CreatedUtc = r.CreatedUtc,
            });
    }
}
