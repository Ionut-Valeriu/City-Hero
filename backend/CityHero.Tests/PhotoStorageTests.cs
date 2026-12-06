using System.Net;
using System.Net.Http.Json;
using System.Text;
using CityHero.DTOs;
using CityHero.Exceptions;
using CityHero.Options;
using CityHero.Services;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Options;

namespace CityHero.Tests;

public class PhotoStorageTests : IDisposable
{
    private static readonly byte[] SampleJpegBytes = [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01];
    private static readonly byte[] SamplePngBytes = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D];

    private readonly string _tempDir;
    private readonly PhotoStorageService _service;

    public PhotoStorageTests()
    {
        _tempDir = Path.Combine(Path.GetTempPath(), $"cityhero-photos-test-{Guid.NewGuid():N}");
        _service = new PhotoStorageService(Microsoft.Extensions.Options.Options.Create(new PhotoStorageOptions
        {
            RootPath = _tempDir,
            MaxFileSizeBytes = 5 * 1024 * 1024
        }));
    }

    public void Dispose()
    {
        if (Directory.Exists(_tempDir))
        {
            Directory.Delete(_tempDir, recursive: true);
        }
    }

    private static IFormFile CreateFormFile(byte[] content, string fileName, string contentType)
    {
        var stream = new MemoryStream(content);
        return new FormFile(stream, 0, content.Length, "file", fileName)
        {
            Headers = new HeaderDictionary(),
            ContentType = contentType
        };
    }

    [Fact]
    public async Task SaveAndOpenPhoto_ValidJpegAndPng_PersistsUniqueFilesAndStreamsExactBytes()
    {
        var jpgFile = CreateFormFile(SampleJpegBytes, "pothole.JPEG", "image/jpeg");
        var pngFile = CreateFormFile(SamplePngBytes, "lamp.png", "image/png");

        var savedJpg = await _service.SavePhotoAsync(jpgFile);
        var savedPng = await _service.SavePhotoAsync(pngFile);

        Assert.NotEqual(savedJpg.FileName, savedPng.FileName);
        Assert.EndsWith(".jpg", savedJpg.FileName);
        Assert.Equal($"/api/photos/{savedJpg.FileName}", savedJpg.PhotoPath);
        Assert.Equal("image/jpeg", savedJpg.ContentType);
        Assert.Equal(SampleJpegBytes.Length, savedJpg.SizeBytes);

        Assert.EndsWith(".png", savedPng.FileName);
        Assert.Equal($"/api/photos/{savedPng.FileName}", savedPng.PhotoPath);
        Assert.Equal("image/png", savedPng.ContentType);
        Assert.Equal(SamplePngBytes.Length, savedPng.SizeBytes);

        var opened = await _service.OpenPhotoAsync(savedPng.FileName);
        Assert.NotNull(opened);
        await using (opened!.Content)
        {
            using var ms = new MemoryStream();
            await opened.Content.CopyToAsync(ms);
            Assert.Equal("image/png", opened.ContentType);
            Assert.Equal(SamplePngBytes, ms.ToArray());
        }

        Assert.True(await _service.DeletePhotoAsync(savedPng.PhotoPath));
        Assert.Null(await _service.OpenPhotoAsync(savedPng.FileName));
        Assert.False(await _service.DeletePhotoAsync(savedPng.PhotoPath));
    }

    [Fact]
    public async Task SavePhoto_RejectsNullOrEmptyFile()
    {
        var exNull = await Assert.ThrowsAsync<ApiException>(() => _service.SavePhotoAsync(null));
        Assert.Equal(StatusCodes.Status400BadRequest, exNull.StatusCode);
        Assert.Equal("VALIDATION_ERROR", exNull.Code);

        var empty = CreateFormFile([], "empty.jpg", "image/jpeg");
        var exEmpty = await Assert.ThrowsAsync<ApiException>(() => _service.SavePhotoAsync(empty));
        Assert.Equal(StatusCodes.Status400BadRequest, exEmpty.StatusCode);
        Assert.Equal("VALIDATION_ERROR", exEmpty.Code);
    }

    [Fact]
    public async Task SavePhoto_RejectsFilesLargerThan5Mb()
    {
        var oversized = new byte[5 * 1024 * 1024 + 1];
        Array.Copy(SampleJpegBytes, oversized, SampleJpegBytes.Length);

        var file = CreateFormFile(oversized, "huge.jpg", "image/jpeg");
        var ex = await Assert.ThrowsAsync<ApiException>(() => _service.SavePhotoAsync(file));

        Assert.Equal(StatusCodes.Status400BadRequest, ex.StatusCode);
        Assert.Equal("VALIDATION_ERROR", ex.Code);
    }

    [Theory]
    [InlineData("malware.exe", "application/octet-stream")]
    [InlineData("anim.gif", "image/gif")]
    [InlineData("doc.pdf", "application/pdf")]
    [InlineData("photo.webp", "image/webp")]
    public async Task SavePhoto_RejectsUnsupportedExtensions(string fileName, string contentType)
    {
        var file = CreateFormFile(SampleJpegBytes, fileName, contentType);
        var ex = await Assert.ThrowsAsync<ApiException>(() => _service.SavePhotoAsync(file));

        Assert.Equal(StatusCodes.Status400BadRequest, ex.StatusCode);
        Assert.Equal("VALIDATION_ERROR", ex.Code);
    }

    [Fact]
    public async Task SavePhoto_RejectsSpoofedContentAndMismatchedMagicBytes()
    {
        // Plain text disguised as .jpg
        var fakeJpg = CreateFormFile(Encoding.UTF8.GetBytes("not actually a jpeg"), "fake.jpg", "image/jpeg");
        var ex1 = await Assert.ThrowsAsync<ApiException>(() => _service.SavePhotoAsync(fakeJpg));
        Assert.Equal(StatusCodes.Status400BadRequest, ex1.StatusCode);

        // PNG bytes disguised as .jpg
        var pngAsJpg = CreateFormFile(SamplePngBytes, "wrong.jpg", "image/jpeg");
        var ex2 = await Assert.ThrowsAsync<ApiException>(() => _service.SavePhotoAsync(pngAsJpg));
        Assert.Equal(StatusCodes.Status400BadRequest, ex2.StatusCode);

        // JPEG bytes disguised as .png
        var jpgAsPng = CreateFormFile(SampleJpegBytes, "wrong.png", "image/png");
        var ex3 = await Assert.ThrowsAsync<ApiException>(() => _service.SavePhotoAsync(jpgAsPng));
        Assert.Equal(StatusCodes.Status400BadRequest, ex3.StatusCode);

        // Wrong Content-Type header
        var badMime = CreateFormFile(SampleJpegBytes, "photo.jpg", "image/png");
        var ex4 = await Assert.ThrowsAsync<ApiException>(() => _service.SavePhotoAsync(badMime));
        Assert.Equal(StatusCodes.Status400BadRequest, ex4.StatusCode);
    }

    [Theory]
    [InlineData("../appsettings.json")]
    [InlineData("..\\appsettings.json")]
    [InlineData("subdir/a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4.jpg")]
    [InlineData("not-a-valid-guid-name.jpg")]
    [InlineData("a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4.gif")]
    public async Task OpenAndDeletePhoto_RejectPathTraversalAndInvalidFileNames(string candidate)
    {
        Assert.Null(await _service.OpenPhotoAsync(candidate));
        Assert.False(await _service.DeletePhotoAsync(candidate));
    }

    [Fact]
    public async Task PhotosEndpoints_EnforceAuthOnUpload_AndServeStoredPhotos()
    {
        var saved = await _service.SavePhotoAsync(CreateFormFile(SamplePngBytes, "street.png", "image/png"));

        await using var factory = new WebApplicationFactory<Program>()
            .WithWebHostBuilder(builder =>
            {
                builder.ConfigureAppConfiguration((_, cfg) =>
                {
                    cfg.AddInMemoryCollection(new Dictionary<string, string?>
                    {
                        ["PhotoStorage:RootPath"] = _tempDir
                    });
                });
            });

        var client = factory.CreateClient();

        // Anonymous GET returns stored photo bytes
        var getResp = await client.GetAsync(saved.PhotoPath);
        Assert.Equal(HttpStatusCode.OK, getResp.StatusCode);
        Assert.Equal("image/png", getResp.Content.Headers.ContentType?.MediaType);
        var downloaded = await getResp.Content.ReadAsByteArrayAsync();
        Assert.Equal(SamplePngBytes, downloaded);

        // Missing photo returns 404 JSON envelope
        var notFoundResp = await client.GetAsync("/api/photos/00000000000000000000000000000000.jpg");
        Assert.Equal(HttpStatusCode.NotFound, notFoundResp.StatusCode);
        var notFoundBody = await notFoundResp.Content.ReadFromJsonAsync<ApiErrorResponse>();
        Assert.NotNull(notFoundBody);
        Assert.Equal("NOT_FOUND", notFoundBody!.Code);

        // Unauthenticated POST returns 401 JSON envelope
        using var multipart = new MultipartFormDataContent();
        multipart.Add(new ByteArrayContent(SampleJpegBytes), "file", "test.jpg");
        var uploadResp = await client.PostAsync("/api/photos", multipart);
        Assert.Equal(HttpStatusCode.Unauthorized, uploadResp.StatusCode);
    }
}
