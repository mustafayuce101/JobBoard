using Microsoft.AspNetCore.Mvc.ModelBinding;

namespace JobsMarketplace.ViewModels;

public class AwsSettingsViewModel
{
    // --- S3 (runtime-configurable) ---------------------------------------
    public string BucketName { get; set; }
    public string Region { get; set; }
    public string BasePath { get; set; }
    public string AccessKey { get; set; }
    public string SecretKey { get; set; }
    public bool CreateBucket { get; set; }

    [BindNever] public bool S3FeatureEnabled { get; set; }
    [BindNever] public bool HasStoredSecretKey { get; set; }

    // --- RDS (info only — setup-time) -----------------------------------
    [BindNever] public string CurrentDatabaseProvider { get; set; }
    [BindNever] public string CurrentConnectionString { get; set; }
}
