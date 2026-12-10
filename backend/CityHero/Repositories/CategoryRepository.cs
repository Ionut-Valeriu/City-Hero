using CityHero.Data;
using CityHero.Data.Entities;
using Microsoft.EntityFrameworkCore;

namespace CityHero.Repositories;

public class CategoryRepository(CityHeroDbContext dbContext) : ICategoryRepository
{
    public Task<List<Category>> GetAllAsync(CancellationToken ct = default)
    {
        return dbContext.Categories
            .AsNoTracking()
            .OrderBy(c => c.Id)
            .ToListAsync(ct);
    }

    public Task<bool> ExistsAsync(int categoryId, CancellationToken ct = default)
    {
        return dbContext.Categories.AnyAsync(c => c.Id == categoryId, ct);
    }
}
