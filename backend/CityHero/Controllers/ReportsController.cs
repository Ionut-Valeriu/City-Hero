using System.Security.Claims;
using CityHero.DTOs;
using CityHero.DTOs.Reports;
using CityHero.Exceptions;
using CityHero.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CityHero.Controllers;

[ApiController]
[Route("api/reports")]
[Authorize(Policy = "ActiveAccount")]
public class ReportsController(IReportService reportService) : ControllerBase
{
    [HttpGet]
    [ProducesResponseType(typeof(List<ReportDto>), StatusCodes.Status200OK)]
    public async Task<ActionResult<List<ReportDto>>> GetReports(
        [FromQuery] string? search,
        [FromQuery] int? categoryId,
        [FromQuery] string? status,
        [FromQuery] bool hideResolved = false,
        [FromQuery] string? sort = "newest",
        [FromQuery] int? page = null,
        [FromQuery] int? pageSize = null,
        CancellationToken ct = default)
    {
        var query = new ReportQueryParameters(search, categoryId, status, hideResolved, sort, page, pageSize);

        if (page.HasValue || pageSize.HasValue)
        {
            var paged = await reportService.GetPagedReportsAsync(query, ct);
            Response.Headers["X-Total-Count"] = paged.TotalCount.ToString();
            Response.Headers["X-Page"] = paged.Page.ToString();
            Response.Headers["X-Page-Size"] = paged.PageSize.ToString();
            return Ok(paged.Items);
        }

        var reports = await reportService.GetReportsAsync(query, ct);
        return Ok(reports);
    }

    [HttpGet("{id:int}")]
    [ProducesResponseType(typeof(ReportDetailsDto), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status404NotFound)]
    public async Task<ActionResult<ReportDetailsDto>> GetById(int id, CancellationToken ct)
    {
        var userId = TryGetCurrentUserId();
        var report = await reportService.GetReportDetailsAsync(id, userId, ct);
        return Ok(report);
    }

    [HttpGet("{id:int}/history")]
    [ProducesResponseType(typeof(List<ReportHistoryItemDto>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status404NotFound)]
    public async Task<ActionResult<List<ReportHistoryItemDto>>> GetHistory(int id, CancellationToken ct)
    {
        var history = await reportService.GetReportHistoryAsync(id, ct);
        return Ok(history);
    }

    [HttpPost]
    [Authorize(Roles = "Citizen", Policy = "ActiveAccount")]
    [ProducesResponseType(typeof(CreateReportResponse), StatusCodes.Status201Created)]
    [ProducesResponseType(typeof(CreateReportResponse), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(DuplicateWarningResponse), StatusCodes.Status409Conflict)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> Create([FromBody] CreateReportRequest request, CancellationToken ct)
    {
        var userId = GetCurrentUserId();
        var result = await reportService.CreateReportAsync(userId, request, ct);

        if (result.DuplicateWarning is not null)
        {
            return Conflict(result.DuplicateWarning);
        }

        if (result.StatusCode == StatusCodes.Status201Created)
        {
            return CreatedAtAction(nameof(GetById), new { id = result.SuccessBody!.Report.Id }, result.SuccessBody);
        }

        return Ok(result.SuccessBody);
    }

    [HttpPost("{id:int}/votes")]
    [Authorize(Roles = "Citizen", Policy = "ActiveAccount")]
    [ProducesResponseType(typeof(CreateReportResponse), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status400BadRequest)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status404NotFound)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status409Conflict)]
    public async Task<ActionResult<CreateReportResponse>> Vote(
        int id,
        [FromBody] VoteReportRequest request,
        CancellationToken ct)
    {
        var userId = GetCurrentUserId();
        var response = await reportService.VoteReportAsync(userId, id, request, ct);
        return Ok(response);
    }

    [HttpPost("{id:int}/confirm")]
    [Authorize(Roles = "Citizen", Policy = "ActiveAccount")]
    [ProducesResponseType(typeof(CreateReportResponse), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status400BadRequest)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status404NotFound)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status409Conflict)]
    public async Task<ActionResult<CreateReportResponse>> Confirm(int id, CancellationToken ct)
    {
        var userId = GetCurrentUserId();
        var response = await reportService.ConfirmReportAsync(userId, id, ct);
        return Ok(response);
    }

    private int? TryGetCurrentUserId()
    {
        var raw = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub");
        return int.TryParse(raw, out var userId) ? userId : null;
    }

    private int GetCurrentUserId()
    {
        return TryGetCurrentUserId()
            ?? throw new ApiException(StatusCodes.Status401Unauthorized, "UNAUTHORIZED", "Token invalid.");
    }
}
