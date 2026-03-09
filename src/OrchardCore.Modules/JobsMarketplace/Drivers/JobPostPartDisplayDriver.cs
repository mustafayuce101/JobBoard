using JobsMarketplace.Models;
using JobsMarketplace.ViewModels;
using OrchardCore.ContentManagement.Display.ContentDisplay;
using OrchardCore.ContentManagement.Display.Models;
using OrchardCore.DisplayManagement.Views;
using OrchardCore.Media;

namespace JobsMarketplace.Drivers;

public sealed class JobPostPartDisplayDriver : ContentPartDisplayDriver<JobPostPart>
{
    private readonly IMediaFileStore _mediaFileStore;

    public JobPostPartDisplayDriver(IMediaFileStore mediaFileStore)
    {
        _mediaFileStore = mediaFileStore;
    }

    public override IDisplayResult Edit(JobPostPart part, BuildPartEditorContext context)
    {
        return Initialize<JobPostPartViewModel>(GetEditorShapeType(context), m =>
        {
            m.Description = part.Description;
            m.Category = part.Category;
            m.PriceAmount = part.PriceAmount;
            m.PriceCurrency = string.IsNullOrEmpty(part.PriceCurrency) ? "USD" : part.PriceCurrency;
            m.Latitude = part.Latitude;
            m.Longitude = part.Longitude;
            m.RadiusMeters = part.RadiusMeters > 0 ? part.RadiusMeters : 5000;
            m.ImageKeysCsv = string.Join(",", part.ImageKeys ?? []);
            m.ImageUrls = (part.ImageKeys ?? []).Select(_mediaFileStore.MapPathToPublicUrl).ToList();
        }).Location("Parts:5");
    }

    public override async Task<IDisplayResult> UpdateAsync(JobPostPart part, UpdatePartEditorContext context)
    {
        var vm = new JobPostPartViewModel();
        await context.Updater.TryUpdateModelAsync(vm, Prefix);

        part.Description = vm.Description;
        part.Category = vm.Category;
        part.PriceAmount = vm.PriceAmount;
        part.PriceCurrency = string.IsNullOrWhiteSpace(vm.PriceCurrency) ? "USD" : vm.PriceCurrency;
        part.Latitude = vm.Latitude;
        part.Longitude = vm.Longitude;
        part.RadiusMeters = vm.RadiusMeters;
        part.ImageKeys = (vm.ImageKeysCsv ?? string.Empty)
            .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
            .Take(5)
            .ToList();

        return Edit(part, context);
    }
}
