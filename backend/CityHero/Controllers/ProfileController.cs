using System.Security.Claims;
using CityHero.DTOs.Profile;
using CityHero.Exceptions;
using CityHero.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CityHero.Controllers;

[ApiController]
[Route("api/profile")]
[Authorize(Roles = "Citizen", Policy = "ActiveAccount")]
public class ProfileController(IProfileService profileService) : ControllerBase
{
    [HttpGet]
    [ProducesResponseType(typeof(CitizenProfileDto), StatusCodes.Status200OK)]
    public async Task<ActionResult<CitizenProfileDto>> GetProfile(CancellationToken ct)
    {
        var raw = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub");
        if (!int.TryParse(raw, out var userId))
        {
            throw new ApiException(StatusCodes.Status401Unauthorized, "UNAUTHORIZED", "Token invalid.");
        }

        var profile = await profileService.GetCitizenProfileAsync(userId, ct);
        return Ok(profile);
    }
}
