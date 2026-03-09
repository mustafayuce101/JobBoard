using JobsMarketplace.Models;
using YesSql.Indexes;

namespace JobsMarketplace.Indexes;

public class JobMessageIndex : MapIndex
{
    public string JobContentItemId { get; set; }
    public string SenderId { get; set; }
    public DateTime SentUtc { get; set; }
}

public class JobMessageIndexProvider : IndexProvider<JobMessage>
{
    public override void Describe(DescribeContext<JobMessage> context)
    {
        context.For<JobMessageIndex>()
            .Map(m => new JobMessageIndex
            {
                JobContentItemId = m.JobContentItemId,
                SenderId = m.SenderId,
                SentUtc = m.SentUtc,
            });
    }
}
