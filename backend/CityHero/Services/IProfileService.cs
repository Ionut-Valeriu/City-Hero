using CityHero.DTOs.Profile;

namespace CityHero.Services;

public interface IProfileService
{
    Task<CitizenProfileDto> GetCitizenProfileAsync(int userId, CancellationToken ct = default);
}
