using CityHero.DTOs.Photos;

namespace CityHero.Services;

public record StoredPhotoResult(Stream Content, string ContentType, string FileName);

public interface IPhotoStorageService
{
    Task<PhotoUploadResponse> SavePhotoAsync(IFormFile? file, CancellationToken ct = default);
    Task<StoredPhotoResult?> OpenPhotoAsync(string fileName, CancellationToken ct = default);
    Task<bool> DeletePhotoAsync(string photoPathOrFileName, CancellationToken ct = default);
}
