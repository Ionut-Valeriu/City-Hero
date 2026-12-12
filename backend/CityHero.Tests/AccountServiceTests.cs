using CityHero.Data.Entities;
using CityHero.DTOs.Account;
using CityHero.Exceptions;
using CityHero.Repositories;
using CityHero.Services;
using Xunit;

namespace CityHero.Tests;

public class AccountServiceTests
{
    private sealed class FakeUserRepository : IUserRepository
    {
        public User? StoredUser { get; set; }
        public int SaveCount { get; private set; }

        public Task<User?> GetByEmailWithInstitutionAsync(string email, CancellationToken ct = default) =>
            Task.FromResult(StoredUser?.Email == email ? StoredUser : null);

        public Task<User?> GetByIdWithInstitutionAsync(int id, CancellationToken ct = default) =>
            Task.FromResult(StoredUser?.Id == id ? StoredUser : null);

        public Task<bool> EmailExistsAsync(string email, CancellationToken ct = default) =>
            Task.FromResult(StoredUser?.Email == email);

        public Task<User> CreateCitizenAsync(User user, CancellationToken ct = default) =>
            Task.FromResult(user);

        public Task<User> RegisterAuthorityAsync(
            string fullName, string email, string passwordHash, string institutionName, string fiscalCode,
            CancellationToken ct = default) => throw new NotImplementedException();

        public Task<bool> IsApprovedAuthorityAsync(int userId, CancellationToken ct = default) =>
            Task.FromResult(true);

        public Task SaveChangesAsync(CancellationToken ct = default)
        {
            SaveCount++;
            return Task.CompletedTask;
        }
    }

    [Fact]
    public async Task UpdateProfileAsync_UpdatesFullNameAndReturnsSummary()
    {
        var repo = new FakeUserRepository
        {
            StoredUser = new User
            {
                Id = 5,
                RoleCode = "Citizen",
                FullName = "Old Name",
                Email = "ion@cityhero.ro",
                PasswordHash = "hash"
            }
        };
        var service = new AccountService(repo, new PasswordService());

        var result = await service.UpdateProfileAsync(5, new UpdateAccountProfileRequest("  Ion Popescu  "));

        Assert.Equal("Ion Popescu", result.FullName);
        Assert.Equal("Citizen", result.Role);
        Assert.Equal(1, repo.SaveCount);
    }

    [Fact]
    public async Task UpdateProfileAsync_TooShortName_ThrowsValidationError()
    {
        var repo = new FakeUserRepository();
        var service = new AccountService(repo, new PasswordService());

        var ex = await Assert.ThrowsAsync<ApiException>(() =>
            service.UpdateProfileAsync(5, new UpdateAccountProfileRequest("A")));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("VALIDATION_ERROR", ex.Code);
    }

    [Fact]
    public async Task ChangePasswordAsync_ValidCurrentPassword_UpdatesHash()
    {
        var passwordService = new PasswordService();
        var user = new User
        {
            Id = 5,
            RoleCode = "Citizen",
            FullName = "Ion Popescu",
            Email = "ion@cityhero.ro"
        };
        user.PasswordHash = passwordService.HashPassword(user, "OldPassword123!");

        var repo = new FakeUserRepository { StoredUser = user };
        var service = new AccountService(repo, passwordService);

        await service.ChangePasswordAsync(5, new ChangePasswordRequest("OldPassword123!", "NewPassword456!"));

        Assert.Equal(1, repo.SaveCount);
        Assert.True(passwordService.VerifyPassword(user, user.PasswordHash, "NewPassword456!"));
        Assert.False(passwordService.VerifyPassword(user, user.PasswordHash, "OldPassword123!"));
    }

    [Fact]
    public async Task ChangePasswordAsync_WrongCurrentPassword_Throws400()
    {
        var passwordService = new PasswordService();
        var user = new User
        {
            Id = 5,
            RoleCode = "Citizen",
            FullName = "Ion Popescu",
            Email = "ion@cityhero.ro"
        };
        user.PasswordHash = passwordService.HashPassword(user, "RealPassword123!");

        var repo = new FakeUserRepository { StoredUser = user };
        var service = new AccountService(repo, passwordService);

        var ex = await Assert.ThrowsAsync<ApiException>(() =>
            service.ChangePasswordAsync(5, new ChangePasswordRequest("WrongPass!", "NewPassword456!")));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("INVALID_CURRENT_PASSWORD", ex.Code);
        Assert.Equal(0, repo.SaveCount);
    }
}
