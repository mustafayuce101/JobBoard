using JobsMarketplace.Indexes;
using JobsMarketplace.Models;
using OrchardCore.ContentManagement.Metadata;
using OrchardCore.ContentManagement.Metadata.Settings;
using OrchardCore.Data.Migration;
using YesSql.Sql;

namespace JobsMarketplace;

public sealed class Migrations : DataMigration
{
    private readonly IContentDefinitionManager _contentDefinitionManager;

    public Migrations(IContentDefinitionManager contentDefinitionManager)
    {
        _contentDefinitionManager = contentDefinitionManager;
    }

    public async Task<int> CreateAsync()
    {
        // --- Content part definitions ---------------------------------------

        await _contentDefinitionManager.AlterPartDefinitionAsync(nameof(JobPostPart), part => part
            .WithDescription("Job post details: description, price, geo coordinates, radius, photos."));

        await _contentDefinitionManager.AlterPartDefinitionAsync(nameof(JobResponsePart), part => part
            .WithDescription("A user's response/offer to a job post."));

        // --- Content types --------------------------------------------------

        await _contentDefinitionManager.AlterTypeDefinitionAsync("JobPost", type => type
            .WithDisplayName("Job Post")
            .Creatable()
            .Listable()
            .Draftable()
            .Versionable()
            .Securable()
            .WithPart("TitlePart", p => p.WithPosition("0"))
            .WithPart(nameof(JobPostPart), p => p.WithPosition("1")));

        await _contentDefinitionManager.AlterTypeDefinitionAsync("JobResponse", type => type
            .WithDisplayName("Job Response")
            .Listable()
            .Securable()
            .WithPart(nameof(JobResponsePart)));

        // --- Map indexes ----------------------------------------------------

        await SchemaBuilder.CreateMapIndexTableAsync<JobPostIndex>(table => table
            .Column<string>("ContentItemId", c => c.WithLength(26))
            .Column<double>("Latitude")
            .Column<double>("Longitude")
            .Column<int>("RadiusMeters")
            .Column<string>("Category", c => c.WithLength(64))
            .Column<string>("OwnerId", c => c.WithLength(26))
            .Column<bool>("Published")
            .Column<bool>("Latest")
            .Column<DateTime>("CreatedUtc", c => c.Nullable()));

        await SchemaBuilder.AlterIndexTableAsync<JobPostIndex>(table => table
            .CreateIndex("IDX_JobPostIndex_Geo",
                "DocumentId",
                "Latitude",
                "Longitude",
                "RadiusMeters",
                "Published",
                "Latest"));

        await SchemaBuilder.AlterIndexTableAsync<JobPostIndex>(table => table
            .CreateIndex("IDX_JobPostIndex_Owner",
                "DocumentId",
                "OwnerId",
                "Published",
                "Latest"));

        await SchemaBuilder.CreateMapIndexTableAsync<JobResponseIndex>(table => table
            .Column<string>("ContentItemId", c => c.WithLength(26))
            .Column<string>("JobContentItemId", c => c.WithLength(26))
            .Column<string>("ResponderId", c => c.WithLength(26))
            .Column<bool>("Published")
            .Column<bool>("Latest")
            .Column<DateTime>("CreatedUtc", c => c.Nullable()));

        await SchemaBuilder.AlterIndexTableAsync<JobResponseIndex>(table => table
            .CreateIndex("IDX_JobResponseIndex_Job",
                "DocumentId",
                "JobContentItemId",
                "Published",
                "Latest"));

        return 1;
    }

    public async Task<int> UpdateFrom1Async()
    {
        await SchemaBuilder.CreateMapIndexTableAsync<UserRatingIndex>(table => table
            .Column<string>("RaterUserId", c => c.WithLength(26))
            .Column<string>("RateeUserId", c => c.WithLength(26))
            .Column<string>("JobContentItemId", c => c.WithLength(26))
            .Column<int>("Stars")
            .Column<DateTime>("CreatedUtc"));

        // Aggregate lookups: "what's the avg for these N users?"
        await SchemaBuilder.AlterIndexTableAsync<UserRatingIndex>(table => table
            .CreateIndex("IDX_UserRatingIndex_Ratee",
                "DocumentId",
                "RateeUserId",
                "Stars"));

        // Uniqueness enforcement happens in code (upsert). Index here just
        // makes the "find my existing rating for this ratee+job" probe cheap.
        await SchemaBuilder.AlterIndexTableAsync<UserRatingIndex>(table => table
            .CreateIndex("IDX_UserRatingIndex_RaterJob",
                "DocumentId",
                "RaterUserId",
                "RateeUserId",
                "JobContentItemId"));

        return 2;
    }

    public async Task<int> UpdateFrom2Async()
    {
        await SchemaBuilder.CreateMapIndexTableAsync<JobMessageIndex>(table => table
            .Column<string>("JobContentItemId", c => c.WithLength(26))
            .Column<string>("SenderId", c => c.WithLength(26))
            .Column<DateTime>("SentUtc"));

        // Poll query: "give me this job's messages, newest first".
        // DocumentId acts as the cursor; it is strictly monotonic so the
        // client filters `id > lastSeen` after fetch.
        await SchemaBuilder.AlterIndexTableAsync<JobMessageIndex>(table => table
            .CreateIndex("IDX_JobMessageIndex_Job",
                "DocumentId",
                "JobContentItemId",
                "SentUtc"));

        return 3;
    }
}
