using JobsMarketplace.ViewModels;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Localization;
using Microsoft.Extensions.Configuration;
using OrchardCore.Admin;
using OrchardCore.DisplayManagement.Notify;
using OrchardCore.Environment.Shell;
using OrchardCore.Environment.Shell.Configuration;

namespace JobsMarketplace.Controllers;

/// <summary>
/// Admin UI for pointing the tenant at AWS services.
///
/// S3:  writes the exact keys the stock OrchardCore.Media.AmazonS3 module
///      expects into the tenant's appsettings.json, enables the feature, then
///      releases the shell so the S3 module re-reads config on rebuild and
///      swaps IMediaFileStore to S3. Zero changes to the S3 module.
///
/// RDS: info-only page. The database provider is baked into ShellSettings at
///      setup time and cannot be hot-swapped — we surface the current config
///      and hand the admin ready-to-paste connection strings.
/// </summary>
[Admin("JobsMarketplace/Aws/{action}", "JobsMarketplaceAws{action}")]
public sealed class AwsAdminController : Controller
{
    private const string S3Section = "OrchardCore_Media_AmazonS3";
    private const string S3FeatureId = "OrchardCore.Media.AmazonS3";

    private readonly IShellHost _shellHost;
    private readonly ShellSettings _shellSettings;
    private readonly IShellConfiguration _shellConfiguration;
    private readonly IShellConfigurationSources _configSources;
    private readonly IShellFeaturesManager _featuresManager;
    private readonly IAuthorizationService _authz;
    private readonly INotifier _notifier;
    private readonly IHtmlLocalizer H;

    public AwsAdminController(
        IShellHost shellHost,
        ShellSettings shellSettings,
        IShellConfiguration shellConfiguration,
        IShellConfigurationSources configSources,
        IShellFeaturesManager featuresManager,
        IAuthorizationService authz,
        INotifier notifier,
        IHtmlLocalizer<AwsAdminController> localizer)
    {
        _shellHost = shellHost;
        _shellSettings = shellSettings;
        _shellConfiguration = shellConfiguration;
        _configSources = configSources;
        _featuresManager = featuresManager;
        _authz = authz;
        _notifier = notifier;
        H = localizer;
    }

    [HttpGet]
    public async Task<IActionResult> Index()
    {
        if (!await _authz.AuthorizeAsync(User, Permissions.ManageAwsSettings))
        {
            return Forbid();
        }

        var section = _shellConfiguration.GetSection(S3Section);
        var creds = section.GetSection("Credentials");

        var model = new AwsSettingsViewModel
        {
            BucketName = section["BucketName"],
            Region = section["Region"],
            BasePath = section["BasePath"],
            AccessKey = creds["AccessKey"],
            CreateBucket = section.GetValue("CreateBucket", false),
            // Never echo the secret back — just indicate one is stored.
            HasStoredSecretKey = !string.IsNullOrEmpty(creds["SecretKey"]),

            S3FeatureEnabled = await _featuresManager.IsFeatureEnabledAsync(S3FeatureId),

            CurrentDatabaseProvider = _shellSettings["DatabaseProvider"],
            CurrentConnectionString = MaskConnectionString(_shellSettings["ConnectionString"]),
        };

        return View(model);
    }

    [HttpPost]
    [ActionName(nameof(Index))]
    public async Task<IActionResult> IndexPost(AwsSettingsViewModel model)
    {
        if (!await _authz.AuthorizeAsync(User, Permissions.ManageAwsSettings))
        {
            return Forbid();
        }

        if (string.IsNullOrWhiteSpace(model.BucketName))
        {
            ModelState.AddModelError(nameof(model.BucketName), "Bucket name is required.");
        }
        if (string.IsNullOrWhiteSpace(model.Region))
        {
            ModelState.AddModelError(nameof(model.Region), "Region is required (e.g. us-east-1).");
        }

        if (!ModelState.IsValid)
        {
            model.S3FeatureEnabled = await _featuresManager.IsFeatureEnabledAsync(S3FeatureId);
            model.CurrentDatabaseProvider = _shellSettings["DatabaseProvider"];
            model.CurrentConnectionString = MaskConnectionString(_shellSettings["ConnectionString"]);
            return View(model);
        }

        // Flat config keys — ShellConfigurationSources writes these verbatim
        // to App_Data/Sites/{tenant}/appsettings.json and layers them into
        // IShellConfiguration on the next shell build. Null value = remove key.
        var data = new Dictionary<string, string>
        {
            [$"{S3Section}:BucketName"] = model.BucketName.Trim(),
            [$"{S3Section}:Region"] = model.Region.Trim(),
            [$"{S3Section}:BasePath"] = string.IsNullOrWhiteSpace(model.BasePath) ? null : model.BasePath.Trim(),
            [$"{S3Section}:CreateBucket"] = model.CreateBucket.ToString(),
            [$"{S3Section}:Credentials:AccessKey"] = string.IsNullOrWhiteSpace(model.AccessKey) ? null : model.AccessKey.Trim(),
        };

        // Only overwrite the secret when the admin actually typed one;
        // leaving the field blank keeps the previously stored value.
        if (!string.IsNullOrWhiteSpace(model.SecretKey))
        {
            data[$"{S3Section}:Credentials:SecretKey"] = model.SecretKey.Trim();
        }

        await _configSources.SaveAsync(_shellSettings.Name, data);

        var wasEnabled = await _featuresManager.IsFeatureEnabledAsync(S3FeatureId);
        if (!wasEnabled)
        {
            // The params-string overload hardcodes force:false and silently
            // bails when dependencies (OrchardCore.Media.Cache) aren't met.
            // Use the IFeatureInfo overload with force:true to pull them in.
            var available = await _featuresManager.GetAvailableFeaturesAsync();
            var s3Feature = available.Where(f => f.Id == S3FeatureId);
            await _featuresManager.EnableFeaturesAsync(s3Feature, force: true);
            await _notifier.SuccessAsync(H["S3 credentials saved and the Amazon S3 media feature has been enabled. Photos now go to S3."]);
        }
        else
        {
            await _notifier.SuccessAsync(H["S3 credentials updated. The site has been reloaded."]);
        }

        // Release only tears down the DI container; it reuses the cached
        // ShellSettings → stale IShellConfiguration → S3 Startup reads the old
        // config and its validation gate silently falls back to local disk.
        // Reload re-reads App_Data/Sites/{tenant}/appsettings.json from disk.
        // EnableFeaturesAsync above also only releases, so we always reload.
        await _shellHost.ReloadShellContextAsync(_shellSettings);

        return RedirectToAction(nameof(Index));
    }

    private static string MaskConnectionString(string raw)
    {
        if (string.IsNullOrEmpty(raw))
        {
            return null;
        }

        // Hide Password=... / Pwd=... segments.
        return System.Text.RegularExpressions.Regex.Replace(
            raw,
            @"(?i)(Password|Pwd)\s*=\s*[^;]*",
            "$1=******");
    }
}
