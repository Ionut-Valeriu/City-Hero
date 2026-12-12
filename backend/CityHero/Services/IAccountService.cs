using CityHero.DTOs.Account;
using CityHero.DTOs.Auth;

namespace CityHero.Services;

public interface IAccountService
{
    Task<UserSummaryDto> UpdateProfileAsync(
        int userId,
        UpdateAccountProfileRequest request,
        CancellationToken ct = default);

    Task ChangePasswordAsync(
        int userId,
        ChangePasswordRequest request,
        CancellationToken ct = default);
}
