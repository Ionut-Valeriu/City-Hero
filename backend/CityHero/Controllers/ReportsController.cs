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
        CancellationToken ct = default)
    {
        var query = new ReportQueryParameters(search, categoryId, status, hideResolved, sort);
        var reports = await reportService.GetReportsAsync(query, ct);
        return Ok(reports);
    }

    [HttpGet("{id:int}")]
    [ProducesResponseType(typeof(ReportDto), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status404NotFound)]
    public async Task<ActionResult<ReportDto>> GetById(int id, CancellationToken ct)
    {
        var report = await reportService.GetReportByIdAsync(id, ct);
        return Ok(report);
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

    private int GetCurrentUserId()
    {
        var raw = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub");
        if (!int.TryParse(raw, out var userId))
        {
            throw new ApiException(StatusCodes.Status401Unauthorized, "UNAUTHORIZED", "Token invalid.");
        }

        return userId;
    }
}
