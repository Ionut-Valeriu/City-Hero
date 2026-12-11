using CityHero.DTOs.CityHealth;

namespace CityHero.Services;

public interface ICityHealthService
{
    Task<CityHealthDto> GetCurrentAsync(CancellationToken ct = default);
}
