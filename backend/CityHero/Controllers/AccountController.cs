using System.Security.Claims;
using CityHero.DTOs.Account;
using CityHero.DTOs.Auth;
using CityHero.Exceptions;
using CityHero.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CityHero.Controllers;

[ApiController]
[Route("api/account")]
[Authorize(Policy = "ActiveAccount")]
public class AccountController(IAccountService accountService) : ControllerBase
{
    [HttpPut("profile")]
    [ProducesResponseType(typeof(UserSummaryDto), StatusCodes.Status200OK)]
    public async Task<ActionResult<UserSummaryDto>> UpdateProfile(
        [FromBody] UpdateAccountProfileRequest request,
        CancellationToken ct)
    {
        var userId = GetCurrentUserId();
        var updated = await accountService.UpdateProfileAsync(userId, request, ct);
        return Ok(updated);
    }

    [HttpPut("password")]
    [ProducesResponseType(StatusCodes.Status200OK)]
    public async Task<IActionResult> ChangePassword(
        [FromBody] ChangePasswordRequest request,
        CancellationToken ct)
    {
        var userId = GetCurrentUserId();
        await accountService.ChangePasswordAsync(userId, request, ct);
        return Ok(new { message = "Parola a fost schimbată cu succes." });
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
