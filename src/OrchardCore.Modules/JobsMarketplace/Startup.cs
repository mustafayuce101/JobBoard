using JobsMarketplace.Drivers;
using JobsMarketplace.Indexes;
using JobsMarketplace.Models;
using Microsoft.Extensions.DependencyInjection;
using OrchardCore.ContentManagement;
using OrchardCore.ContentManagement.Display.ContentDisplay;
using OrchardCore.Data;
using OrchardCore.Data.Migration;
using OrchardCore.Modules;
using OrchardCore.Navigation;
using OrchardCore.Security.Permissions;

namespace JobsMarketplace;

public sealed class Startup : StartupBase
{
    public override void ConfigureServices(IServiceCollection services)
    {
        services.AddDataMigration<Migrations>();
        services.AddPermissionProvider<Permissions>();
        services.AddNavigationProvider<AdminMenu>();

        services.AddContentPart<JobPostPart>()
            .UseDisplayDriver<JobPostPartDisplayDriver>();
        services.AddContentPart<JobResponsePart>();

        services.AddIndexProvider<JobPostIndexProvider>();
        services.AddIndexProvider<JobResponseIndexProvider>();
        services.AddIndexProvider<UserRatingIndexProvider>();
        services.AddIndexProvider<JobMessageIndexProvider>();
    }
}
