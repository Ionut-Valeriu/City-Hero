using CityHero.Data;
using CityHero.Data.Views;
using Microsoft.EntityFrameworkCore;

namespace CityHero.Repositories;

public class ProfileRepository(CityHeroDbContext dbContext) : IProfileRepository
{
    public Task<UserScoreView?> GetUserScoreAsync(int userId, CancellationToken ct = default)
    {
        return dbContext.UserScores
            .AsNoTracking()
            .FirstOrDefaultAsync(s => s.UserId == userId, ct);
    }
}
