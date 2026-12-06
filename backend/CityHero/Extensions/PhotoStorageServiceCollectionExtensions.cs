using CityHero.Options;
using CityHero.Services;

namespace CityHero.Extensions;

public static class PhotoStorageServiceCollectionExtensions
{
    public static IServiceCollection AddPhotoStorageFeature(
        this IServiceCollection services,
        IConfiguration configuration)
    {
        services
            .AddOptions<PhotoStorageOptions>()
            .Bind(configuration.GetSection(PhotoStorageOptions.SectionName))
            .PostConfigure(opts =>
            {
                var envPhotosPath = Environment.GetEnvironmentVariable("PHOTOS_PATH");
                if (!string.IsNullOrWhiteSpace(envPhotosPath))
                {
                    opts.RootPath = envPhotosPath;
                }
            });

        services.AddSingleton<IPhotoStorageService, PhotoStorageService>();
        return services;
    }
}
