using CityHero.Data.Entities;
using CityHero.Data.Views;
using CityHero.DTOs.Reports;
using CityHero.Exceptions;
using CityHero.Repositories;
using CityHero.Services;
using Microsoft.AspNetCore.Http;

namespace CityHero.Tests;

public class ProximityAndReportServiceUnitTests
{
    [Fact]
    public void GeoDistanceCalculator_ComputesAccurateMeters()
    {
        // Same point -> 0 m
        Assert.Equal(0.0, GeoDistanceCalculator.CalculateMeters(44.430000m, 26.100000m, 44.430000m, 26.100000m), 3);

        // ~5.5 m north (0.00005 deg lat ~= 5.56 m)
        var under10m = GeoDistanceCalculator.CalculateMeters(44.430000m, 26.100000m, 44.430050m, 26.100000m);
        Assert.InRange(under10m, 4.0, 9.9);

        // ~25 m north (0.000225 deg lat ~= 25.0 m)
        var between10And50m = GeoDistanceCalculator.CalculateMeters(44.430000m, 26.100000m, 44.430225m, 26.100000m);
        Assert.InRange(between10And50m, 20.0, 30.0);

        // ~111 m north (0.001 deg lat ~= 111.2 m)
        var over50m = GeoDistanceCalculator.CalculateMeters(44.430000m, 26.100000m, 44.431000m, 26.100000m);
        Assert.InRange(over50m, 100.0, 120.0);
    }

    [Fact]
    public void ReportDto_EnforcesGdprAnonymity_NoAuthorIdentityProperties()
    {
        var propNames = typeof(ReportDto).GetProperties().Select(p => p.Name).ToHashSet(StringComparer.OrdinalIgnoreCase);

        Assert.DoesNotContain("AuthorId", propNames);
        Assert.DoesNotContain("UserId", propNames);
        Assert.DoesNotContain("AuthorName", propNames);
        Assert.DoesNotContain("FullName", propNames);
        Assert.DoesNotContain("Email", propNames);
    }

    [Theory]
    [InlineData(999, "Descriere suficient de lungă", 3, 44.43, 26.10, null, "categoryId")]
    [InlineData(1, "scurt", 3, 44.43, 26.10, null, "description")]
    [InlineData(1, "Descriere suficient de lungă", 0, 44.43, 26.10, null, "severity")]
    [InlineData(1, "Descriere suficient de lungă", 6, 44.43, 26.10, null, "severity")]
    [InlineData(1, "Descriere suficient de lungă", 3, 95.0, 26.10, null, "location")]
    [InlineData(1, "Descriere suficient de lungă", 3, 44.43, 26.10, "/etc/passwd", "photoPath")]
    public async Task CreateReportAsync_RejectsInvalidInputWithRomanianValidationError(
        int categoryId,
        string description,
        byte severity,
        double lat,
        double lon,
        string? photoPath,
        string expectedField)
    {
        var sut = CreateSut(out _, out _);

        var ex = await Assert.ThrowsAsync<ApiException>(() => sut.CreateReportAsync(
            10,
            new CreateReportRequest(categoryId, description, severity, (decimal)lat, (decimal)lon, photoPath)));

        Assert.Equal(StatusCodes.Status400BadRequest, ex.StatusCode);
        Assert.Equal("VALIDATION_ERROR", ex.Code);
        Assert.NotNull(ex.Errors);
        Assert.Contains(expectedField, ex.Errors!.Keys);
    }

    [Fact]
    public async Task CreateReportAsync_Under10m_AutoConfirmsAnotherCitizensReport()
    {
        var sut = CreateSut(out var reportRepo, out var profileRepo);
        reportRepo.Seed(101, authorId: 1, categoryId: 1, lat: 44.430000m, lon: 26.100000m);
        profileRepo.SetScore(userId: 2, xp: 98, level: 1);

        var result = await sut.CreateReportAsync(
            userId: 2,
            new CreateReportRequest(1, "Aceeași groapă la 5 metri", 3, 44.430040m, 26.100000m));

        Assert.Equal(StatusCodes.Status200OK, result.StatusCode);
        Assert.NotNull(result.SuccessBody);
        Assert.Equal("AutoConfirmed", result.SuccessBody!.Outcome);
        Assert.Equal(101, result.SuccessBody.Report.Id);
        Assert.Equal(1, result.SuccessBody.Report.Confirmations);
        Assert.Equal(100, result.SuccessBody.CurrentXp);
        Assert.Equal(2, result.SuccessBody.CurrentLevel);
        Assert.True(result.SuccessBody.LeveledUp);
    }

    [Fact]
    public async Task CreateReportAsync_Under10m_OwnReport_Throws409Conflict()
    {
        var sut = CreateSut(out var reportRepo, out _);
        reportRepo.Seed(101, authorId: 1, categoryId: 1, lat: 44.430000m, lon: 26.100000m);

        var ex = await Assert.ThrowsAsync<ApiException>(() => sut.CreateReportAsync(
            userId: 1,
            new CreateReportRequest(1, "Încerc să raportez din nou", 3, 44.430030m, 26.100000m)));

        Assert.Equal(StatusCodes.Status409Conflict, ex.StatusCode);
        Assert.Equal("DUPLICATE_OWN_REPORT", ex.Code);
    }

    [Fact]
    public async Task CreateReportAsync_Between10And50m_Returns409Warning_AndAllowsForceCreate()
    {
        var sut = CreateSut(out var reportRepo, out _);
        reportRepo.Seed(101, authorId: 1, categoryId: 1, lat: 44.430000m, lon: 26.100000m);

        // First call without ForceCreate -> 409 NEARBY_DUPLICATE_WARNING
        var warning = await sut.CreateReportAsync(
            userId: 2,
            new CreateReportRequest(1, "Altă problemă la 25m distanță", 4, 44.430225m, 26.100000m, ForceCreate: false));

        Assert.Equal(StatusCodes.Status409Conflict, warning.StatusCode);
        Assert.NotNull(warning.DuplicateWarning);
        Assert.Equal("NEARBY_DUPLICATE_WARNING", warning.DuplicateWarning!.Code);
        Assert.Equal(101, warning.DuplicateWarning.NearbyReport.Report.Id);
        Assert.InRange(warning.DuplicateWarning.NearbyReport.DistanceMeters, 10.0, 50.0);

        // Retry with ForceCreate: true -> 201 Created
        var created = await sut.CreateReportAsync(
            userId: 2,
            new CreateReportRequest(1, "Altă problemă la 25m distanță", 4, 44.430225m, 26.100000m, ForceCreate: true));

        Assert.Equal(StatusCodes.Status201Created, created.StatusCode);
        Assert.NotNull(created.SuccessBody);
        Assert.Equal("Created", created.SuccessBody!.Outcome);
        Assert.NotEqual(101, created.SuccessBody.Report.Id);
    }

    [Fact]
    public async Task CreateReportAsync_Over50m_CreatesNewReportAndAwardsXp()
    {
        var sut = CreateSut(out var reportRepo, out var profileRepo);
        reportRepo.Seed(101, authorId: 1, categoryId: 1, lat: 44.430000m, lon: 26.100000m);
        profileRepo.SetScore(userId: 2, xp: 90, level: 1);

        var created = await sut.CreateReportAsync(
            userId: 2,
            new CreateReportRequest(1, "Problemă nouă la peste 100m", 5, 44.431000m, 26.100000m));

        Assert.Equal(StatusCodes.Status201Created, created.StatusCode);
        Assert.Equal("Created", created.SuccessBody!.Outcome);
        Assert.Equal(100, created.SuccessBody.CurrentXp);
        Assert.Equal(2, created.SuccessBody.CurrentLevel);
        Assert.True(created.SuccessBody.LeveledUp);
    }

    private static ReportService CreateSut(
        out FakeReportRepository reportRepo,
        out FakeProfileRepository profileRepo)
    {
        var categoryRepo = new FakeCategoryRepository();
        profileRepo = new FakeProfileRepository();
        reportRepo = new FakeReportRepository(profileRepo);
        return new ReportService(categoryRepo, reportRepo, profileRepo);
    }

    private sealed class FakeCategoryRepository : ICategoryRepository
    {
        private readonly List<Category> _cats =
        [
            new Category { Id = 1, Name = "Străzi / Alei / Trotuare / Poduri" },
            new Category { Id = 2, Name = "Iluminat public" }
        ];

        public Task<List<Category>> GetAllAsync(CancellationToken ct = default) => Task.FromResult(_cats);
        public Task<bool> ExistsAsync(int categoryId, CancellationToken ct = default) =>
            Task.FromResult(_cats.Any(c => c.Id == categoryId));
    }

    private sealed class FakeProfileRepository : IProfileRepository
    {
        private readonly Dictionary<int, UserScoreView> _scores = new();

        public void SetScore(int userId, int xp, int level)
        {
            _scores[userId] = new UserScoreView { UserId = userId, Xp = xp, Level = level };
        }

        public void AddXp(int userId, int delta)
        {
            var current = _scores.TryGetValue(userId, out var s) ? s : new UserScoreView { UserId = userId, Xp = 0, Level = 1 };
            current.Xp += delta;
            current.Level = current.Xp / 100 + 1;
            _scores[userId] = current;
        }

        public Task<UserScoreView?> GetUserScoreAsync(int userId, CancellationToken ct = default) =>
            Task.FromResult<UserScoreView?>(_scores.TryGetValue(userId, out var s) ? s : new UserScoreView { UserId = userId, Xp = 0, Level = 1 });
    }

    private sealed class FakeReportRepository(FakeProfileRepository profileRepo) : IReportRepository
    {
        private readonly List<ReportDetailView> _reports = [];
        private readonly HashSet<(int UserId, int ReportId)> _votes = [];
        private int _nextId = 200;

        public void Seed(int id, int authorId, int categoryId, decimal lat, decimal lon, string status = "Registered")
        {
            _reports.Add(new ReportDetailView
            {
                Id = id,
                CategoryId = categoryId,
                CategoryName = "Străzi / Alei / Trotuare / Poduri",
                Description = "Sesizare existentă de test",
                Severity = 3,
                Latitude = lat,
                Longitude = lon,
                AuthorId = authorId,
                CreatedAt = DateTime.UtcNow,
                Status = status,
                StatusDate = DateTime.UtcNow,
                HeatScore = 30
            });
        }

        public Task<List<ReportDetailView>> GetOpenByCategoryAsync(int categoryId, CancellationToken ct = default) =>
            Task.FromResult(_reports.Where(r => r.CategoryId == categoryId && r.Status is "Registered" or "InReview" or "InProgress").ToList());

        public Task<ReportDetailView> CreateReportAsync(
            int userId, int categoryId, string description, byte severity, decimal latitude, decimal longitude, string? photoPath,
            CancellationToken ct = default)
        {
            var r = new ReportDetailView
            {
                Id = _nextId++,
                CategoryId = categoryId,
                CategoryName = "Străzi / Alei / Trotuare / Poduri",
                Description = description,
                Severity = severity,
                Latitude = latitude,
                Longitude = longitude,
                PhotoPath = photoPath,
                AuthorId = userId,
                CreatedAt = DateTime.UtcNow,
                Status = "Registered",
                StatusDate = DateTime.UtcNow,
                HeatScore = severity * 10
            };
            _reports.Add(r);
            profileRepo.AddXp(userId, 10);
            return Task.FromResult(r);
        }

        public Task AddConfirmActionAsync(int userId, int reportId, CancellationToken ct = default) =>
            AddVoteActionAsync(userId, reportId, "Confirm", ct);

        public Task AddVoteActionAsync(int userId, int reportId, string voteType, CancellationToken ct = default)
        {
            _votes.Add((userId, reportId));
            var r = _reports.Single(x => x.Id == reportId);
            if (voteType == "Confirm")
            {
                r.Confirmations++;
            }
            else
            {
                r.Denials++;
            }
            r.HeatScore = Math.Max(0, r.Severity * 10 + (r.Confirmations - r.Denials) * 5);
            profileRepo.AddXp(userId, 2);
            return Task.CompletedTask;
        }

        public Task<bool> HasUserVotedAsync(int userId, int reportId, CancellationToken ct = default) =>
            Task.FromResult(_votes.Contains((userId, reportId)));

        public Task<string?> GetUserVoteAsync(int userId, int reportId, CancellationToken ct = default) =>
            Task.FromResult<string?>(_votes.Contains((userId, reportId)) ? "Confirm" : null);

        public Task AddStatusChangeActionAsync(int authorityUserId, int reportId, string newStatus, string note, CancellationToken ct = default)
        {
            var r = _reports.Single(x => x.Id == reportId);
            r.Status = newStatus;
            r.StatusDate = DateTime.UtcNow;
            return Task.CompletedTask;
        }

        public Task<List<ReportHistoryView>> GetHistoryAsync(int reportId, CancellationToken ct = default) =>
            Task.FromResult(new List<ReportHistoryView>());

        public Task<List<ReportDetailView>> QueryAsync(ReportQueryParameters query, CancellationToken ct = default) =>
            Task.FromResult(_reports.Where(r => r.Status != "Deleted").ToList());

        public Task<int> CountAsync(ReportQueryParameters query, CancellationToken ct = default) =>
            Task.FromResult(_reports.Count(r => r.Status != "Deleted"));

        public Task<ReportDetailView?> GetByIdAsync(int reportId, CancellationToken ct = default) =>
            Task.FromResult(_reports.FirstOrDefault(r => r.Id == reportId && r.Status != "Deleted"));

        public Task<List<ReportDetailView>> GetByAuthorAsync(int authorId, CancellationToken ct = default) =>
            Task.FromResult(_reports.Where(r => r.AuthorId == authorId && r.Status != "Deleted").ToList());
    }
}
