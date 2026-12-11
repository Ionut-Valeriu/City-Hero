using CityHero.Data;
using CityHero.Data.Views;
using Microsoft.EntityFrameworkCore;

namespace CityHero.Repositories;

public class CityHealthRepository(CityHeroDbContext dbContext) : ICityHealthRepository
{
    public Task<CityHealthView?> GetCurrentAsync(CancellationToken ct = default)
    {
        return dbContext.CityHealth
            .AsNoTracking()
            .FirstOrDefaultAsync(ct);
    }
}
