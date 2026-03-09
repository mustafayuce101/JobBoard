using Microsoft.Extensions.Localization;
using OrchardCore.Navigation;

namespace JobsMarketplace;

public sealed class AdminMenu : AdminNavigationProvider
{
    private readonly IStringLocalizer S;

    public AdminMenu(IStringLocalizer<AdminMenu> localizer)
    {
        S = localizer;
    }

    protected override ValueTask BuildAsync(NavigationBuilder builder)
    {
        builder
            .Add(S["Configuration"], configuration => configuration
                .Add(S["AWS (S3 + RDS)"], S["AWS (S3 + RDS)"].PrefixPosition(), entry => entry
                    .AddClass("aws")
                    .Id("aws")
                    .Action("Index", "AwsAdmin", "JobsMarketplace")
                    .Permission(Permissions.ManageAwsSettings)
                    .LocalNav()
                )
            );

        return ValueTask.CompletedTask;
    }
}
