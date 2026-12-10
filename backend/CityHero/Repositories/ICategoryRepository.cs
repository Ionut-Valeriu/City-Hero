using CityHero.Data.Entities;

namespace CityHero.Repositories;

public interface ICategoryRepository
{
    Task<List<Category>> GetAllAsync(CancellationToken ct = default);
    Task<bool> ExistsAsync(int categoryId, CancellationToken ct = default);
}
