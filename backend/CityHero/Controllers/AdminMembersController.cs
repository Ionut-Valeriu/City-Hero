using CityHero.DTOs.Admin;
using CityHero.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CityHero.Controllers;

[ApiController]
[Route("api/admin/members")]
[Authorize(Roles = "Admin", Policy = "ActiveAccount")]
public class AdminMembersController(IAdminMemberService adminMemberService) : ControllerBase
{
    [HttpGet]
    [ProducesResponseType(typeof(List<InstitutionMemberDto>), StatusCodes.Status200OK)]
    public async Task<ActionResult<List<InstitutionMemberDto>>> GetMembers(
        [FromQuery] string? status,
        CancellationToken ct)
    {
        var members = await adminMemberService.GetMembersAsync(status, ct);
        return Ok(members);
    }

    [HttpPut("{userId:int}")]
    [ProducesResponseType(typeof(InstitutionMemberDto), StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status204NoContent)]
    public async Task<IActionResult> ReviewMember(
        int userId,
        [FromBody] ReviewMemberRequest request,
        CancellationToken ct)
    {
        var updated = await adminMemberService.ReviewMemberAsync(
            userId, request.Approved, request.ZoneIds, request.CategoryIds, ct);
        if (updated is null)
        {
            return NoContent();
        }

        return Ok(updated);
    }

    [HttpPut("{userId:int}/coverage")]
    [ProducesResponseType(typeof(InstitutionMemberDto), StatusCodes.Status200OK)]
    public async Task<ActionResult<InstitutionMemberDto>> UpdateCoverage(
        int userId,
        [FromBody] UpdateInstitutionCoverageRequest request,
        CancellationToken ct)
    {
        var updated = await adminMemberService.UpdateCoverageAsync(
            userId, request.ZoneIds ?? [], request.CategoryIds ?? [], ct);
        return Ok(updated);
    }
}
