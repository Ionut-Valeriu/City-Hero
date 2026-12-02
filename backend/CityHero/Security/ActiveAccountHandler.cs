using System.Security.Claims;
using CityHero.Repositories;
using Microsoft.AspNetCore.Authorization;

namespace CityHero.Security;

public class ActiveAccountHandler(IUserRepository userRepository)
    : AuthorizationHandler<ActiveAccountRequirement>
{
    protected override async Task HandleRequirementAsync(
        AuthorizationHandlerContext context,
        ActiveAccountRequirement requirement)
    {
        if (context.User.Identity?.IsAuthenticated != true)
        {
            return;
        }

        var role = context.User.FindFirstValue(ClaimTypes.Role);
        if (role != "Authority")
        {
            context.Succeed(requirement);
            return;
        }

        var userIdRaw = context.User.FindFirstValue(ClaimTypes.NameIdentifier)
            ?? context.User.FindFirstValue("sub");

        if (!int.TryParse(userIdRaw, out var userId))
        {
            return;
        }

        if (await userRepository.IsApprovedAuthorityAsync(userId))
        {
            context.Succeed(requirement);
        }
    }
}
