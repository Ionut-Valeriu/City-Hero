using System.Security.Claims;
using CityHero.DTOs;
using CityHero.DTOs.Authority;
using CityHero.DTOs.Reports;
using CityHero.Exceptions;
using CityHero.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CityHero.Controllers;

[ApiController]
[Route("api/authority/reports")]
[Authorize(Roles = "Authority", Policy = "ActiveAccount")]
public class AuthorityReportsController(IReportService reportService) : ControllerBase
{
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
        CancellationToken ct = default)
    {
        var query = new ReportQueryParameters(search, categoryId, status, hideResolved, sort, page, pageSize);
        var paged = await reportService.GetPagedReportsAsync(query, ct);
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
        var raw = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub");
        if (!int.TryParse(raw, out var authorityUserId))
        {
            throw new ApiException(StatusCodes.Status401Unauthorized, "UNAUTHORIZED", "Token invalid.");
        }

        var response = await reportService.UpdateStatusAsync(authorityUserId, id, request, ct);
        return Ok(response);
    }
}
