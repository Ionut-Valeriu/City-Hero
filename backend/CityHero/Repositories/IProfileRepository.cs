using CityHero.Data.Views;

namespace CityHero.Repositories;

public interface IProfileRepository
{
    Task<UserScoreView?> GetUserScoreAsync(int userId, CancellationToken ct = default);
}
