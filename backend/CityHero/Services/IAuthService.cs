using CityHero.DTOs.Auth;

namespace CityHero.Services;

public interface IAuthService
{
    Task<AuthResponse> RegisterAsync(RegisterRequest request, CancellationToken ct = default);
    Task<AuthResponse> LoginAsync(LoginRequest request, CancellationToken ct = default);
    Task<UserSummaryDto> GetCurrentUserAsync(int userId, CancellationToken ct = default);
}
