using CityHero.DTOs;
using CityHero.DTOs.Photos;
using CityHero.Exceptions;
using CityHero.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CityHero.Controllers;

[ApiController]
[Route("api/photos")]
public class PhotosController(IPhotoStorageService photoStorageService) : ControllerBase
{
    private const long MaxMultipartBodyBytes = 6 * 1024 * 1024; // Allow 5 MB image + multipart boundary overhead

    [HttpPost]
    [Authorize(Roles = "Citizen", Policy = "ActiveAccount")]
    [Consumes("multipart/form-data")]
    [RequestSizeLimit(MaxMultipartBodyBytes)]
    [ProducesResponseType(typeof(PhotoUploadResponse), StatusCodes.Status201Created)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status400BadRequest)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status401Unauthorized)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status403Forbidden)]
    public async Task<ActionResult<PhotoUploadResponse>> Upload(IFormFile? file, CancellationToken ct)
    {
        var saved = await photoStorageService.SavePhotoAsync(file, ct);
        return Created(saved.PhotoPath, saved);
    }

    [HttpGet("{fileName}")]
    [AllowAnonymous]
    [ResponseCache(Duration = 86400, Location = ResponseCacheLocation.Any)]
    [ProducesResponseType(StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status404NotFound)]
    public async Task<IActionResult> Get(string fileName, CancellationToken ct)
    {
        var result = await photoStorageService.OpenPhotoAsync(fileName, ct);
        if (result is null)
        {
            throw new ApiException(
                StatusCodes.Status404NotFound,
                "NOT_FOUND",
                "Fotografia solicitată nu există.");
        }

        return File(result.Content, result.ContentType, enableRangeProcessing: true);
    }
}
