using CityHero.Data.Views;

namespace CityHero.Repositories;

public interface ICityHealthRepository
{
    Task<CityHealthView?> GetCurrentAsync(CancellationToken ct = default);
}
