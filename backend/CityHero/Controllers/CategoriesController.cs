using CityHero.DTOs.Reports;
using CityHero.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CityHero.Controllers;

[ApiController]
[Route("api/categories")]
[Authorize(Policy = "ActiveAccount")]
public class CategoriesController(IReportService reportService) : ControllerBase
{
    [HttpGet]
    [ProducesResponseType(typeof(List<CategoryDto>), StatusCodes.Status200OK)]
    public async Task<ActionResult<List<CategoryDto>>> GetAll(CancellationToken ct)
    {
        var categories = await reportService.GetCategoriesAsync(ct);
        return Ok(categories);
    }
}
