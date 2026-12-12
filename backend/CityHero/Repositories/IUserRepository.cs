using CityHero.Data.Entities;

namespace CityHero.Repositories;

public interface IUserRepository
{
    Task<User?> GetByEmailWithInstitutionAsync(string email, CancellationToken ct = default);
    Task<User?> GetByIdWithInstitutionAsync(int id, CancellationToken ct = default);
    Task<bool> EmailExistsAsync(string email, CancellationToken ct = default);
    Task<User> CreateCitizenAsync(User user, CancellationToken ct = default);
    Task<User> RegisterAuthorityAsync(
        string fullName,
        string email,
        string passwordHash,
        string institutionName,
        string fiscalCode,
        CancellationToken ct = default);
    Task<bool> IsApprovedAuthorityAsync(int userId, CancellationToken ct = default);
    Task SaveChangesAsync(CancellationToken ct = default);
}
