using CityHero.DTOs.CityHealth;
using CityHero.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CityHero.Controllers;

[ApiController]
[Route("api/cityhealth")]
[Authorize(Policy = "ActiveAccount")]
public class CityHealthController(ICityHealthService cityHealthService) : ControllerBase
{
    [HttpGet]
    [ProducesResponseType(typeof(CityHealthDto), StatusCodes.Status200OK)]
    public async Task<ActionResult<CityHealthDto>> GetCityHealth(CancellationToken ct)
    {
        var health = await cityHealthService.GetCurrentAsync(ct);
        return Ok(health);
    }
}
