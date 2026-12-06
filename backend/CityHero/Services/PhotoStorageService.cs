using System.Text.RegularExpressions;
using CityHero.DTOs.Photos;
using CityHero.Exceptions;
using CityHero.Options;
using Microsoft.Extensions.Options;

namespace CityHero.Services;

public partial class PhotoStorageService(IOptions<PhotoStorageOptions> options) : IPhotoStorageService
{
    private static readonly byte[] JpegMagic = [0xFF, 0xD8, 0xFF];
    private static readonly byte[] PngMagic = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

    private static readonly HashSet<string> AllowedJpegContentTypes = new(StringComparer.OrdinalIgnoreCase)
    {
        "image/jpeg",
        "image/jpg"
    };

    private static readonly HashSet<string> AllowedPngContentTypes = new(StringComparer.OrdinalIgnoreCase)
    {
        "image/png"
    };

    [GeneratedRegex("^[a-f0-9]{32}\\.(jpg|png)$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex SafeFileNameRegex();

    private readonly PhotoStorageOptions _options = options.Value;

    public async Task<PhotoUploadResponse> SavePhotoAsync(IFormFile? file, CancellationToken ct = default)
    {
        if (file is null || file.Length == 0)
        {
            throw ValidationError("Fișierul foto este obligatoriu și nu poate fi gol.");
        }

        if (file.Length > _options.MaxFileSizeBytes)
        {
            var maxMb = _options.MaxFileSizeBytes / (1024 * 1024);
            throw ValidationError($"Fotografia depășește dimensiunea maximă permisă de {maxMb} MB.");
        }

        var ext = Path.GetExtension(file.FileName ?? string.Empty).ToLowerInvariant();
        var (canonicalExt, canonicalContentType) = ext switch
        {
            ".jpg" or ".jpeg" => (".jpg", "image/jpeg"),
            ".png" => (".png", "image/png"),
            _ => throw ValidationError("Sunt acceptate doar fotografii în format JPG sau PNG.")
        };

        if (!string.IsNullOrWhiteSpace(file.ContentType))
        {
            var validContentType = canonicalExt == ".jpg"
                ? AllowedJpegContentTypes.Contains(file.ContentType)
                : AllowedPngContentTypes.Contains(file.ContentType);

            if (!validContentType)
            {
                throw ValidationError("Tipul fișierului nu corespunde formatului JPG sau PNG.");
            }
        }

        var header = new byte[PngMagic.Length];
        int bytesRead;
        await using (var readStream = file.OpenReadStream())
        {
            bytesRead = await ReadExactlyUpToAsync(readStream, header, ct);
        }

        var matchesMagic = canonicalExt == ".jpg"
            ? bytesRead >= JpegMagic.Length && header.AsSpan(0, JpegMagic.Length).SequenceEqual(JpegMagic)
            : bytesRead >= PngMagic.Length && header.AsSpan(0, PngMagic.Length).SequenceEqual(PngMagic);

        if (!matchesMagic)
        {
            throw ValidationError("Conținutul fișierului nu este o imagine JPG sau PNG validă.");
        }

        var rootDir = Path.GetFullPath(_options.RootPath);
        Directory.CreateDirectory(rootDir);

        var fileName = $"{Guid.NewGuid():N}{canonicalExt}";
        var fullPath = Path.GetFullPath(Path.Combine(rootDir, fileName));
        EnsurePathWithinRoot(rootDir, fullPath);

        await using (var src = file.OpenReadStream())
        await using (var dst = new FileStream(fullPath, FileMode.CreateNew, FileAccess.Write, FileShare.None, 81920, useAsync: true))
        {
            await src.CopyToAsync(dst, ct);
        }

        return new PhotoUploadResponse(
            FileName: fileName,
            PhotoPath: $"/api/photos/{fileName}",
            ContentType: canonicalContentType,
            SizeBytes: file.Length);
    }

    public Task<StoredPhotoResult?> OpenPhotoAsync(string fileName, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(fileName) || !SafeFileNameRegex().IsMatch(fileName))
        {
            return Task.FromResult<StoredPhotoResult?>(null);
        }

        var normalized = fileName.ToLowerInvariant();
        var rootDir = Path.GetFullPath(_options.RootPath);
        var fullPath = Path.GetFullPath(Path.Combine(rootDir, normalized));
        EnsurePathWithinRoot(rootDir, fullPath);

        if (!File.Exists(fullPath))
        {
            return Task.FromResult<StoredPhotoResult?>(null);
        }

        var contentType = normalized.EndsWith(".png", StringComparison.Ordinal)
            ? "image/png"
            : "image/jpeg";

        Stream stream = new FileStream(fullPath, FileMode.Open, FileAccess.Read, FileShare.Read, 81920, useAsync: true);
        return Task.FromResult<StoredPhotoResult?>(new StoredPhotoResult(stream, contentType, normalized));
    }

    public Task<bool> DeletePhotoAsync(string photoPathOrFileName, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(photoPathOrFileName))
        {
            return Task.FromResult(false);
        }

        var candidate = photoPathOrFileName.StartsWith("/api/photos/", StringComparison.OrdinalIgnoreCase)
            ? photoPathOrFileName["/api/photos/".Length..]
            : photoPathOrFileName;

        if (!SafeFileNameRegex().IsMatch(candidate))
        {
            return Task.FromResult(false);
        }

        var rootDir = Path.GetFullPath(_options.RootPath);
        var fullPath = Path.GetFullPath(Path.Combine(rootDir, candidate.ToLowerInvariant()));
        EnsurePathWithinRoot(rootDir, fullPath);

        if (!File.Exists(fullPath))
        {
            return Task.FromResult(false);
        }

        File.Delete(fullPath);
        return Task.FromResult(true);
    }

    private static async Task<int> ReadExactlyUpToAsync(Stream stream, byte[] buffer, CancellationToken ct)
    {
        var total = 0;
        while (total < buffer.Length)
        {
            var read = await stream.ReadAsync(buffer.AsMemory(total, buffer.Length - total), ct);
            if (read == 0)
            {
                break;
            }

            total += read;
        }

        return total;
    }

    private static void EnsurePathWithinRoot(string rootDir, string fullPath)
    {
        var rootWithSep = rootDir.EndsWith(Path.DirectorySeparatorChar)
            ? rootDir
            : rootDir + Path.DirectorySeparatorChar;

        if (!fullPath.StartsWith(rootWithSep, StringComparison.Ordinal))
        {
            throw new ApiException(
                StatusCodes.Status400BadRequest,
                "VALIDATION_ERROR",
                "Calea fișierului foto nu este validă.");
        }
    }

    private static ApiException ValidationError(string message) =>
        new(
            StatusCodes.Status400BadRequest,
            "VALIDATION_ERROR",
            "Fotografia încărcată nu este validă.",
            new Dictionary<string, string[]> { ["file"] = [message] });
}
