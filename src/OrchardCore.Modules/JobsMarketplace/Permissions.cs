using OrchardCore;
using OrchardCore.Security.Permissions;

namespace JobsMarketplace;

public sealed class Permissions : IPermissionProvider
{
    public static readonly Permission CreateJobPost = new("JobsMarketplace.CreateJobPost", "Create job posts via the API");
    public static readonly Permission RespondToJobPost = new("JobsMarketplace.RespondToJobPost", "Respond to job posts via the API");
    public static readonly Permission ManageAwsSettings = new("JobsMarketplace.ManageAwsSettings", "Manage AWS (S3 / RDS) settings");

    private static readonly IEnumerable<Permission> _all =
    [
        CreateJobPost,
        RespondToJobPost,
        ManageAwsSettings,
    ];

    public Task<IEnumerable<Permission>> GetPermissionsAsync()
        => Task.FromResult(_all);

    public IEnumerable<PermissionStereotype> GetDefaultStereotypes() =>
    [
        new PermissionStereotype
        {
            Name = OrchardCoreConstants.Roles.Authenticated,
            Permissions = [CreateJobPost, RespondToJobPost],
        },
        new PermissionStereotype
        {
            Name = OrchardCoreConstants.Roles.Administrator,
            Permissions = [ManageAwsSettings],
        },
    ];
}
