using OrchardCore.Modules.Manifest;

[assembly: Module(
    Name = "Jobs Marketplace",
    Author = "Local Jobs Team",
    Website = "https://localhost",
    Version = "1.0.0"
)]

[assembly: Feature(
    Id = "JobsMarketplace",
    Name = "Jobs Marketplace",
    Description = "Local jobs marketplace with geo-located job posts, photo uploads, and a REST API for the iOS client.",
    Category = "Content",
    Dependencies =
    [
        "OrchardCore.Contents",
        "OrchardCore.Title",
        "OrchardCore.Media",
    ]
)]
