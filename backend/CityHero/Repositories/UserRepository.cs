using System.Data;
using CityHero.Data;
using CityHero.Data.Entities;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;

namespace CityHero.Repositories;

public class UserRepository(CityHeroDbContext dbContext) : IUserRepository
{
    public Task<User?> GetByEmailWithInstitutionAsync(string email, CancellationToken ct = default)
    {
        return dbContext.Users
            .Include(u => u.InstitutionMember)
                .ThenInclude(m => m!.Institution)
            .FirstOrDefaultAsync(u => u.Email == email, ct);
    }

    public Task<User?> GetByIdWithInstitutionAsync(int id, CancellationToken ct = default)
    {
        return dbContext.Users
            .Include(u => u.InstitutionMember)
                .ThenInclude(m => m!.Institution)
            .FirstOrDefaultAsync(u => u.Id == id, ct);
    }

    public Task<bool> EmailExistsAsync(string email, CancellationToken ct = default)
    {
        return dbContext.Users.AnyAsync(u => u.Email == email, ct);
    }

    public async Task<User> CreateCitizenAsync(User user, CancellationToken ct = default)
    {
        dbContext.Users.Add(user);
        await dbContext.SaveChangesAsync(ct);
        return user;
    }

    public async Task<User> RegisterAuthorityAsync(
        string fullName,
        string email,
        string passwordHash,
        string institutionName,
        string fiscalCode,
        CancellationToken ct = default)
    {
        var userIdParam = new SqlParameter("@UserId", SqlDbType.Int)
        {
            Direction = ParameterDirection.Output
        };

        await dbContext.Database.ExecuteSqlRawAsync(
            "EXEC usp_RegisterAuthority @FullName, @Email, @PasswordHash, @InstitutionName, @FiscalCode, @UserId OUTPUT",
            [
                new SqlParameter("@FullName", SqlDbType.NVarChar, 100) { Value = fullName },
                new SqlParameter("@Email", SqlDbType.NVarChar, 100) { Value = email },
                new SqlParameter("@PasswordHash", SqlDbType.NVarChar, 256) { Value = passwordHash },
                new SqlParameter("@InstitutionName", SqlDbType.NVarChar, 150) { Value = institutionName },
                new SqlParameter("@FiscalCode", SqlDbType.VarChar, 10) { Value = fiscalCode },
                userIdParam
            ],
            ct);

        var userId = (int)userIdParam.Value!;
        return (await GetByIdWithInstitutionAsync(userId, ct))!;
    }

    public Task<bool> IsApprovedAuthorityAsync(int userId, CancellationToken ct = default)
    {
        return dbContext.InstitutionMembers
            .AnyAsync(m => m.UserId == userId && m.ApprovedAt != null, ct);
    }

    public Task SaveChangesAsync(CancellationToken ct = default)
    {
        return dbContext.SaveChangesAsync(ct);
    }
}
