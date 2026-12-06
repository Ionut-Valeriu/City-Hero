namespace CityHero.Options;

public class PhotoStorageOptions
{
    public const string SectionName = "PhotoStorage";

    public string RootPath { get; set; } = "uploads/photos";
    public long MaxFileSizeBytes { get; set; } = 5 * 1024 * 1024; // 5 MB
}
