using System.Security.Claims;
using CityHero.DTOs;
using CityHero.DTOs.Authority;
using CityHero.DTOs.Reports;
using CityHero.DTOs.Zones;
using CityHero.Exceptions;
using CityHero.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CityHero.Controllers;

[ApiController]
[Route("api/authority/reports")]
[Authorize(Roles = "Authority", Policy = "ActiveAccount")]
public class AuthorityReportsController(
    IReportService reportService,
    IAuthorityRoutingService routingService) : ControllerBase
{
    [HttpGet("coverage")]
    [ProducesResponseType(typeof(AuthorityCoverageDto), StatusCodes.Status200OK)]
    public async Task<ActionResult<AuthorityCoverageDto>> GetMyCoverage(CancellationToken ct)
    {
        var authorityUserId = GetAuthorityUserId();
        var coverage = await routingService.GetAuthorityCoverageAsync(authorityUserId, ct);
        return Ok(coverage);
    }

    [HttpGet]
    [ProducesResponseType(typeof(PagedReportsDto), StatusCodes.Status200OK)]
    public async Task<ActionResult<PagedReportsDto>> GetPrioritizedQueue(
        [FromQuery] string? search,
        [FromQuery] int? categoryId,
        [FromQuery] string? status,
        [FromQuery] bool hideResolved = false,
        [FromQuery] string? sort = "heat_desc",
        [FromQuery] int page = 1,
        [FromQuery] int pageSize = 20,
        [FromQuery] string scope = "assigned",
        CancellationToken ct = default)
    {
        var authorityUserId = GetAuthorityUserId();
        var query = new ReportQueryParameters(search, categoryId, status, hideResolved, sort, page, pageSize);
        var paged = await reportService.GetAuthorityPagedReportsAsync(authorityUserId, query, scope, ct);
        return Ok(paged);
    }

    [HttpPut("{id:int}/status")]
    [ProducesResponseType(typeof(UpdateReportStatusResponse), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status400BadRequest)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status403Forbidden)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status404NotFound)]
    public async Task<ActionResult<UpdateReportStatusResponse>> UpdateStatus(
        int id,
        [FromBody] UpdateReportStatusRequest request,
        CancellationToken ct)
    {
        var authorityUserId = GetAuthorityUserId();
        var response = await reportService.UpdateStatusAsync(authorityUserId, id, request, ct);
        return Ok(response);
    }

    private int GetAuthorityUserId()
    {
        var raw = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub");
        if (!int.TryParse(raw, out var authorityUserId))
        {
            throw new ApiException(StatusCodes.Status401Unauthorized, "UNAUTHORIZED", "Token invalid.");
        }

        return authorityUserId;
    }
}
