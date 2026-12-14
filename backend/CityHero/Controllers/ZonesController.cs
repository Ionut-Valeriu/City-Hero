using CityHero.DTOs.Zones;
using CityHero.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CityHero.Controllers;

[ApiController]
[Route("api/zones")]
public class ZonesController(IAuthorityRoutingService routingService) : ControllerBase
{
    [HttpGet]
    [AllowAnonymous]
    [ProducesResponseType(typeof(List<CoverageZoneDto>), StatusCodes.Status200OK)]
    public async Task<ActionResult<List<CoverageZoneDto>>> GetZones(CancellationToken ct)
    {
        var zones = await routingService.GetZonesAsync(ct);
        return Ok(zones);
    }

    [HttpGet("resolve")]
    [Authorize(Policy = "ActiveAccount")]
    [ProducesResponseType(typeof(ReportRoutingPreviewDto), StatusCodes.Status200OK)]
    public async Task<ActionResult<ReportRoutingPreviewDto>> Resolve(
        [FromQuery] decimal lat,
        [FromQuery] decimal lon,
        [FromQuery] int? categoryId,
        CancellationToken ct)
    {
        var preview = await routingService.ResolveRoutingAsync(lat, lon, categoryId, ct);
        return Ok(preview);
    }
}
