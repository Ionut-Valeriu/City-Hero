using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using CityHero.Data.Entities;
using CityHero.DTOs.Auth;
using CityHero.Exceptions;
using CityHero.Options;
using CityHero.Repositories;
using CityHero.Services;
using Microsoft.Extensions.Options;

namespace CityHero.Tests;

public class AuthServiceUnitTests
{
    private readonly PasswordService _passwordService = new();
    private readonly JwtTokenService _jwtService = new(Microsoft.Extensions.Options.Options.Create(new JwtOptions
    {
        Issuer = "CityHero",
        Audience = "CityHeroClient",
        Key = "UnitTest-CityHero-Jwt-Signing-Key-AtLeast32Bytes!!",
        ExpirationMinutes = 60
    }));

    [Fact]
    public void PasswordService_HashesWithUniqueSalt_AndVerifiesCorrectly()
    {
        var user = new User { Id = 1, Email = "a@b.ro", FullName = "Ana", RoleCode = "Citizen" };
        var hash1 = _passwordService.HashPassword(user, "Secret123!");
        var hash2 = _passwordService.HashPassword(user, "Secret123!");

        Assert.NotEqual("Secret123!", hash1);
        Assert.NotEqual(hash1, hash2); // unique salt per hash
        Assert.True(_passwordService.VerifyPassword(user, hash1, "Secret123!"));
        Assert.False(_passwordService.VerifyPassword(user, hash1, "WrongPass1!"));
    }

    [Fact]
    public void JwtTokenService_IncludesRoleAndUserClaims()
    {
        var user = new User { Id = 42, Email = "admin@cityhero.ro", FullName = "Admin", RoleCode = "Admin" };
        var (token, expiresAt) = _jwtService.GenerateToken(user);

        Assert.True(expiresAt > DateTime.UtcNow);
        var parsed = new JwtSecurityTokenHandler().ReadJwtToken(token);
        Assert.Equal("42", parsed.Subject);
        Assert.Equal("Admin", parsed.Claims.First(c => c.Type == ClaimTypes.Role).Value);
        Assert.Equal("admin@cityhero.ro", parsed.Claims.First(c => c.Type == JwtRegisteredClaimNames.Email).Value);
    }

    [Theory]
    [InlineData("Citizen", "Ana", "not-an-email", "Password123!", null, null, "email")]
    [InlineData("Citizen", "Ana", "ana@test.ro", "short", null, null, "password")]
    [InlineData("Admin", "Hack", "hack@test.ro", "Password123!", null, null, "accountType")]
    [InlineData("Authority", "Ion", "ion@prim.ro", "Password123!", "Primaria", "12AB34", "fiscalCode")]
    [InlineData("Authority", "Ion", "ion@prim.ro", "Password123!", "", "123456", "institutionName")]
    public async Task RegisterAsync_RejectsInvalidInput(
        string accountType,
        string fullName,
        string email,
        string password,
        string? institutionName,
        string? fiscalCode,
        string expectedErrorField)
    {
        var repo = new InMemoryUserRepository();
        var sut = new AuthService(repo, _passwordService, _jwtService);

        var ex = await Assert.ThrowsAsync<ApiException>(() =>
            sut.RegisterAsync(new RegisterRequest(accountType, fullName, email, password, institutionName, fiscalCode)));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("VALIDATION_ERROR", ex.Code);
        Assert.NotNull(ex.Errors);
        Assert.Contains(expectedErrorField, ex.Errors!.Keys);
    }

    [Fact]
    public async Task RegisterAsync_Citizen_ReturnsJwtImmediately()
    {
        var repo = new InMemoryUserRepository();
        var sut = new AuthService(repo, _passwordService, _jwtService);

        var result = await sut.RegisterAsync(new RegisterRequest("Citizen", "Ana Pop", "Ana@Test.RO", "Password123!"));

        Assert.False(result.PendingApproval);
        Assert.False(string.IsNullOrWhiteSpace(result.Token));
        Assert.Equal("Citizen", result.User.Role);
        Assert.Equal("ana@test.ro", result.User.Email);
    }

    [Fact]
    public async Task RegisterAsync_Authority_ReturnsPendingAndBlocksLoginUntilApproved()
    {
        var repo = new InMemoryUserRepository();
        var sut = new AuthService(repo, _passwordService, _jwtService);

        var registered = await sut.RegisterAsync(new RegisterRequest(
            "Authority", "Maria Ionescu", "maria@primaria.ro", "Password123!", "Primaria S1", "4505359"));

        Assert.True(registered.PendingApproval);
        Assert.Null(registered.Token);

        // Login must fail with 403 while ApprovedAt IS NULL
        var blocked = await Assert.ThrowsAsync<ApiException>(() =>
            sut.LoginAsync(new LoginRequest("maria@primaria.ro", "Password123!")));
        Assert.Equal(403, blocked.StatusCode);
        Assert.Equal("INSTITUTION_NOT_APPROVED", blocked.Code);

        // Approve account -> login succeeds
        repo.Approve(registered.User.Id);
        var loggedIn = await sut.LoginAsync(new LoginRequest("maria@primaria.ro", "Password123!"));
        Assert.False(loggedIn.PendingApproval);
        Assert.False(string.IsNullOrWhiteSpace(loggedIn.Token));
        Assert.Equal("Authority", loggedIn.User.Role);
    }

    [Fact]
    public async Task AdminMemberService_ApproveAndRejectPending_EnforcesRules()
    {
        var memberRepo = new InMemoryMemberRepository();
        var pending = memberRepo.AddPending(10, "Ion Auth", "ion@prim.ro", "Primaria", "123456");
        var approved = memberRepo.AddApproved(11, "Vasile Auth", "vasile@prim.ro", "Primaria", "123456");
        var sut = new AdminMemberService(memberRepo);

        // Rejecting already-approved fails with 409
        var conflict = await Assert.ThrowsAsync<ApiException>(() => sut.ReviewMemberAsync(approved.UserId, false));
        Assert.Equal(409, conflict.StatusCode);
        Assert.Equal("ALREADY_APPROVED", conflict.Code);

        // Rejecting pending succeeds and returns null
        var rejectedResult = await sut.ReviewMemberAsync(pending.UserId, false);
        Assert.Null(rejectedResult);
        Assert.Empty(await sut.GetMembersAsync("pending"));

        // Approving a new pending account sets ApprovedAt
        var pending2 = memberRepo.AddPending(12, "Elena Auth", "elena@prim.ro", "Primaria", "123456");
        var approvedResult = await sut.ReviewMemberAsync(pending2.UserId, true);
        Assert.NotNull(approvedResult);
        Assert.NotNull(approvedResult!.ApprovedAt);
    }

    private sealed class InMemoryUserRepository : IUserRepository
    {
        private readonly List<User> _users = [];
        private int _nextId = 1;

        public Task<User?> GetByEmailWithInstitutionAsync(string email, CancellationToken ct = default) =>
            Task.FromResult(_users.FirstOrDefault(u => u.Email.Equals(email, StringComparison.OrdinalIgnoreCase)));

        public Task<User?> GetByIdWithInstitutionAsync(int id, CancellationToken ct = default) =>
            Task.FromResult(_users.FirstOrDefault(u => u.Id == id));

        public Task<bool> EmailExistsAsync(string email, CancellationToken ct = default) =>
            Task.FromResult(_users.Any(u => u.Email.Equals(email, StringComparison.OrdinalIgnoreCase)));

        public Task<User> CreateCitizenAsync(User user, CancellationToken ct = default)
        {
            user.Id = _nextId++;
            user.CreatedAt = DateTime.UtcNow;
            _users.Add(user);
            return Task.FromResult(user);
        }

        public Task<User> RegisterAuthorityAsync(
            string fullName, string email, string passwordHash, string institutionName, string fiscalCode,
            CancellationToken ct = default)
        {
            var inst = new Institution { Id = 1, Name = institutionName, FiscalCode = fiscalCode };
            var user = new User
            {
                Id = _nextId++,
                RoleCode = "Authority",
                FullName = fullName,
                Email = email,
                PasswordHash = passwordHash,
                CreatedAt = DateTime.UtcNow
            };
            user.InstitutionMember = new InstitutionMember
            {
                UserId = user.Id,
                InstitutionId = inst.Id,
                ApprovedAt = null,
                User = user,
                Institution = inst
            };
            _users.Add(user);
            return Task.FromResult(user);
        }

        public Task<bool> IsApprovedAuthorityAsync(int userId, CancellationToken ct = default) =>
            Task.FromResult(_users.Any(u => u.Id == userId && u.InstitutionMember?.ApprovedAt != null));

        public Task SaveChangesAsync(CancellationToken ct = default) => Task.CompletedTask;

        public void Approve(int userId)
        {
            var user = _users.Single(u => u.Id == userId);
            user.InstitutionMember!.ApprovedAt = DateTime.UtcNow;
        }
    }

    private sealed class InMemoryMemberRepository : IInstitutionMemberRepository
    {
        private readonly List<InstitutionMember> _members = [];

        public InstitutionMember AddPending(int userId, string name, string email, string instName, string cif)
        {
            var inst = new Institution { Id = 1, Name = instName, FiscalCode = cif };
            var user = new User { Id = userId, RoleCode = "Authority", FullName = name, Email = email, CreatedAt = DateTime.UtcNow };
            var member = new InstitutionMember { UserId = userId, InstitutionId = inst.Id, User = user, Institution = inst };
            _members.Add(member);
            return member;
        }

        public InstitutionMember AddApproved(int userId, string name, string email, string instName, string cif)
        {
            var m = AddPending(userId, name, email, instName, cif);
            m.ApprovedAt = DateTime.UtcNow;
            return m;
        }

        public Task<List<InstitutionMember>> GetMembersAsync(string? status, CancellationToken ct = default)
        {
            IEnumerable<InstitutionMember> q = _members;
            if (status == "pending") q = q.Where(m => m.ApprovedAt == null);
            else if (status == "approved") q = q.Where(m => m.ApprovedAt != null);
            return Task.FromResult(q.ToList());
        }

        public Task<InstitutionMember?> GetByUserIdAsync(int userId, CancellationToken ct = default) =>
            Task.FromResult(_members.FirstOrDefault(m => m.UserId == userId));

        public Task<InstitutionMember> ApproveAsync(InstitutionMember member, DateTime approvedAt, CancellationToken ct = default)
        {
            member.ApprovedAt = approvedAt;
            return Task.FromResult(member);
        }

        public Task RejectPendingAsync(InstitutionMember member, CancellationToken ct = default)
        {
            _members.Remove(member);
            return Task.CompletedTask;
        }
    }
}
