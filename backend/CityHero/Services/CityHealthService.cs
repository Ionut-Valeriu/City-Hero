using CityHero.DTOs.CityHealth;
using CityHero.Repositories;

namespace CityHero.Services;

public class CityHealthService(ICityHealthRepository cityHealthRepository) : ICityHealthService
{
    public async Task<CityHealthDto> GetCurrentAsync(CancellationToken ct = default)
    {
        var current = await cityHealthRepository.GetCurrentAsync(ct);
        if (current is null)
        {
            return new CityHealthDto(100, "Green");
        }

        return new CityHealthDto(current.CityHealth, current.Tier);
    }
}
