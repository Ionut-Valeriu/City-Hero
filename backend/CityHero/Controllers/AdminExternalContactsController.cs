using CityHero.DTOs.Admin;
using CityHero.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CityHero.Controllers;

[ApiController]
[Route("api/admin/external-contacts")]
[Authorize(Roles = "Admin", Policy = "ActiveAccount")]
public class AdminExternalContactsController(IAuthorityRoutingService routingService) : ControllerBase
{
    [HttpGet]
    [ProducesResponseType(typeof(List<ExternalAuthorityContactDto>), StatusCodes.Status200OK)]
    public async Task<ActionResult<List<ExternalAuthorityContactDto>>> GetAll(CancellationToken ct)
    {
        var items = await routingService.GetExternalContactsAsync(ct);
        return Ok(items);
    }

    [HttpPost]
    [ProducesResponseType(typeof(ExternalAuthorityContactDto), StatusCodes.Status201Created)]
    public async Task<ActionResult<ExternalAuthorityContactDto>> Create(
        [FromBody] UpsertExternalContactRequest request,
        CancellationToken ct)
    {
        var created = await routingService.CreateExternalContactAsync(request, ct);
        return StatusCode(StatusCodes.Status201Created, created);
    }

    [HttpPut("{id:int}")]
    [ProducesResponseType(typeof(ExternalAuthorityContactDto), StatusCodes.Status200OK)]
    public async Task<ActionResult<ExternalAuthorityContactDto>> Update(
        int id,
        [FromBody] UpsertExternalContactRequest request,
        CancellationToken ct)
    {
        var updated = await routingService.UpdateExternalContactAsync(id, request, ct);
        return Ok(updated);
    }

    [HttpDelete("{id:int}")]
    [ProducesResponseType(StatusCodes.Status204NoContent)]
    public async Task<IActionResult> Delete(int id, CancellationToken ct)
    {
        await routingService.DeleteExternalContactAsync(id, ct);
        return NoContent();
    }
}
