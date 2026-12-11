using CityHero.Data.Entities;
using CityHero.Data.Views;
using CityHero.DTOs.Authority;
using CityHero.DTOs.Photos;
using CityHero.DTOs.Reports;
using CityHero.Exceptions;
using CityHero.Repositories;
using CityHero.Services;
using Microsoft.AspNetCore.Http;

namespace CityHero.Tests;

public class Sprint3ServicesUnitTests
{
    [Fact]
    public async Task VoteReportAsync_ConfirmAndDeny_UpdateCountsHeatScoreAndXp()
    {
        var (service, reportRepo, _, _) = BuildFixture();
        reportRepo.Seed(10, authorId: 1, categoryId: 1, severity: 3, status: "Registered");

        var confirm = await service.VoteReportAsync(2, 10, new VoteReportRequest("Confirm"));
        Assert.Equal("Confirmed", confirm.Outcome);
        Assert.Equal(1, confirm.Report.Confirmations);
        Assert.Equal(0, confirm.Report.Denials);
        Assert.Equal(35, confirm.Report.HeatScore);
        Assert.Equal(2, confirm.CurrentXp);

        var deny = await service.VoteReportAsync(3, 10, new VoteReportRequest("deny"));
        Assert.Equal("Denied", deny.Outcome);
        Assert.Equal(1, deny.Report.Confirmations);
        Assert.Equal(1, deny.Report.Denials);
        Assert.Equal(30, deny.Report.HeatScore);
        Assert.Equal(2, deny.CurrentXp);
    }

    [Fact]
    public async Task VoteReportAsync_RejectsInvalidType_SelfVote_DuplicateVote_AndClosedReport()
    {
        var (service, reportRepo, _, _) = BuildFixture();
        reportRepo.Seed(10, authorId: 1, categoryId: 1, severity: 3, status: "Registered");
        reportRepo.Seed(11, authorId: 1, categoryId: 1, severity: 3, status: "Resolved");

        var badType = await Assert.ThrowsAsync<ApiException>(() =>
            service.VoteReportAsync(2, 10, new VoteReportRequest("Upvote")));
        Assert.Equal(StatusCodes.Status400BadRequest, badType.StatusCode);
        Assert.Equal("VALIDATION_ERROR", badType.Code);

        var selfVote = await Assert.ThrowsAsync<ApiException>(() =>
            service.VoteReportAsync(1, 10, new VoteReportRequest("Confirm")));
        Assert.Equal(StatusCodes.Status409Conflict, selfVote.StatusCode);
        Assert.Equal("SELF_VOTE_NOT_ALLOWED", selfVote.Code);

        await service.VoteReportAsync(2, 10, new VoteReportRequest("Confirm"));
        var dupVote = await Assert.ThrowsAsync<ApiException>(() =>
            service.VoteReportAsync(2, 10, new VoteReportRequest("Deny")));
        Assert.Equal(StatusCodes.Status409Conflict, dupVote.StatusCode);
        Assert.Equal("ALREADY_VOTED", dupVote.Code);

        var closedVote = await Assert.ThrowsAsync<ApiException>(() =>
            service.VoteReportAsync(2, 11, new VoteReportRequest("Confirm")));
        Assert.Equal(StatusCodes.Status400BadRequest, closedVote.StatusCode);
        Assert.Equal("BUSINESS_RULE_VIOLATION", closedVote.Code);
    }

    [Fact]
    public async Task UpdateStatusAsync_EnforcesMandatoryNote_AndSequentialLifecycle()
    {
        var (service, reportRepo, _, _) = BuildFixture();
        reportRepo.Seed(20, authorId: 1, categoryId: 1, severity: 4, status: "Registered");

        // Missing note -> 400 VALIDATION_ERROR
        var missingNote = await Assert.ThrowsAsync<ApiException>(() =>
            service.UpdateStatusAsync(99, 20, new UpdateReportStatusRequest("InReview", "   ")));
        Assert.Equal(StatusCodes.Status400BadRequest, missingNote.StatusCode);
        Assert.Equal("VALIDATION_ERROR", missingNote.Code);

        // Skipping Registered -> Resolved -> 400 BUSINESS_RULE_VIOLATION
        var illegalJump = await Assert.ThrowsAsync<ApiException>(() =>
            service.UpdateStatusAsync(99, 20, new UpdateReportStatusRequest("Resolved", "Sărit")));
        Assert.Equal(StatusCodes.Status400BadRequest, illegalJump.StatusCode);
        Assert.Equal("BUSINESS_RULE_VIOLATION", illegalJump.Code);

        // Valid Registered -> InReview -> InProgress -> Resolved
        var r1 = await service.UpdateStatusAsync(99, 20, new UpdateReportStatusRequest("InReview", "Preluat"));
        Assert.Equal("InReview", r1.Report.Status);
        Assert.Equal("Preluat", r1.Report.LatestAuthorityNote);

        var r2 = await service.UpdateStatusAsync(99, 20, new UpdateReportStatusRequest("InProgress", "În lucru"));
        Assert.Equal("InProgress", r2.Report.Status);

        var r3 = await service.UpdateStatusAsync(99, 20, new UpdateReportStatusRequest("Resolved", "Reparat complet"));
        Assert.Equal("Resolved", r3.Report.Status);
        Assert.Equal("Reparat complet", r3.Report.LatestAuthorityNote);
        Assert.Equal(4, r3.Report.History.Count);
    }

    [Fact]
    public async Task CreateReportAsync_CleansUpOrphanPhoto_OnAutoConfirmAndFailure_ButKeepsOnWarning()
    {
        var (service, reportRepo, _, photoStorage) = BuildFixture();
        reportRepo.Seed(30, authorId: 1, categoryId: 1, severity: 3, status: "Registered", lat: 44.435500m, lon: 26.102500m);

        const string warningPhoto = "/api/photos/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.jpg";
        const string autoConfirmPhoto = "/api/photos/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb.jpg";
        const string failedPhoto = "/api/photos/cccccccccccccccccccccccccccccccc.jpg";

        // 10-50m warning: must NOT delete photo so user can reuse it with ForceCreate=true
        var warn = await service.CreateReportAsync(2, new CreateReportRequest(
            1, "Sesizare la ~25m cu fotografie atașată.", 3, 44.435725m, 26.102500m, warningPhoto));
        Assert.NotNull(warn.DuplicateWarning);
        Assert.DoesNotContain(warningPhoto, photoStorage.DeletedPaths);

        // <10m auto-confirm: must delete unused uploaded photo
        var auto = await service.CreateReportAsync(2, new CreateReportRequest(
            1, "Sesizare la ~3m cu fotografie orfană.", 3, 44.435520m, 26.102500m, autoConfirmPhoto));
        Assert.Equal("AutoConfirmed", auto.SuccessBody!.Outcome);
        Assert.Contains(autoConfirmPhoto, photoStorage.DeletedPaths);

        // DB failure on create: must clean up photo before rethrowing
        reportRepo.ThrowOnCreate = true;
        await Assert.ThrowsAsync<InvalidOperationException>(() =>
            service.CreateReportAsync(2, new CreateReportRequest(
                1, "Sesizare departe dar care eșuează în DB.", 3, 44.450000m, 26.120000m, failedPhoto)));
        Assert.Contains(failedPhoto, photoStorage.DeletedPaths);
    }

    [Fact]
    public async Task CityHealthService_ReturnsViewValue_OrDefaultsTo100Green()
    {
        var emptyService = new CityHealthService(new FakeCityHealthRepository(null));
        var fallback = await emptyService.GetCurrentAsync();
        Assert.Equal(100, fallback.CityHealth);
        Assert.Equal("Green", fallback.Tier);

        var populatedService = new CityHealthService(new FakeCityHealthRepository(new CityHealthView
        {
            CityHealth = 58,
            Tier = "Renovation"
        }));
        var current = await populatedService.GetCurrentAsync();
        Assert.Equal(58, current.CityHealth);
        Assert.Equal("Renovation", current.Tier);
    }

    private static (ReportService Service, FakeReportRepo Reports, FakeProfileRepo Profiles, FakePhotoStorage Photos) BuildFixture()
    {
        var profiles = new FakeProfileRepo();
        var reports = new FakeReportRepo(profiles);
        var photos = new FakePhotoStorage();
        var service = new ReportService(new FakeCategoryRepo(), reports, profiles, photos);
        return (service, reports, profiles, photos);
    }

    private sealed class FakeCityHealthRepository(CityHealthView? value) : ICityHealthRepository
    {
        public Task<CityHealthView?> GetCurrentAsync(CancellationToken ct = default) => Task.FromResult(value);
    }

    private sealed class FakePhotoStorage : IPhotoStorageService
    {
        public List<string> DeletedPaths { get; } = [];

        public Task<PhotoUploadResponse> SavePhotoAsync(IFormFile? file, CancellationToken ct = default) =>
            throw new NotSupportedException();

        public Task<StoredPhotoResult?> OpenPhotoAsync(string fileName, CancellationToken ct = default) =>
            throw new NotSupportedException();

        public Task<bool> DeletePhotoAsync(string photoPathOrFileName, CancellationToken ct = default)
        {
            DeletedPaths.Add(photoPathOrFileName);
            return Task.FromResult(true);
        }
    }

    private sealed class FakeCategoryRepo : ICategoryRepository
    {
        private readonly List<Category> _cats = [new() { Id = 1, Name = "Străzi" }];
        public Task<List<Category>> GetAllAsync(CancellationToken ct = default) => Task.FromResult(_cats);
        public Task<bool> ExistsAsync(int categoryId, CancellationToken ct = default) => Task.FromResult(categoryId == 1);
    }

    private sealed class FakeProfileRepo : IProfileRepository
    {
        private readonly Dictionary<int, UserScoreView> _scores = new();

        public void AddXp(int userId, int delta)
        {
            var s = _scores.TryGetValue(userId, out var existing) ? existing : new UserScoreView { UserId = userId, Xp = 0, Level = 1 };
            s.Xp += delta;
            s.Level = s.Xp / 100 + 1;
            _scores[userId] = s;
        }

        public Task<UserScoreView?> GetUserScoreAsync(int userId, CancellationToken ct = default) =>
            Task.FromResult<UserScoreView?>(_scores.TryGetValue(userId, out var s) ? s : new UserScoreView { UserId = userId, Xp = 0, Level = 1 });
    }

    private sealed class FakeReportRepo(FakeProfileRepo profiles) : IReportRepository
    {
        private readonly List<ReportDetailView> _reports = [];
        private readonly Dictionary<(int UserId, int ReportId), string> _votes = new();
        private readonly List<ReportHistoryView> _history = [];
        private long _nextHistoryId = 1;
        public bool ThrowOnCreate { get; set; }

        public void Seed(int id, int authorId, int categoryId, byte severity, string status, decimal lat = 44.43m, decimal lon = 26.10m)
        {
            _reports.Add(new ReportDetailView
            {
                Id = id,
                CategoryId = categoryId,
                CategoryName = "Străzi",
                Description = "Sesizare de test Sprint 3",
                Severity = severity,
                Latitude = lat,
                Longitude = lon,
                AuthorId = authorId,
                CreatedAt = DateTime.UtcNow,
                Status = status,
                StatusDate = DateTime.UtcNow,
                HeatScore = severity * 10
            });
            _history.Add(new ReportHistoryView
            {
                Id = _nextHistoryId++,
                ReportId = id,
                Type = "Create",
                Status = "Registered",
                CreatedAt = DateTime.UtcNow
            });
        }

        public Task<List<ReportDetailView>> GetOpenByCategoryAsync(int categoryId, CancellationToken ct = default) =>
            Task.FromResult(_reports.Where(r => r.CategoryId == categoryId && r.Status is "Registered" or "InReview" or "InProgress").ToList());

        public Task<ReportDetailView> CreateReportAsync(int userId, int categoryId, string description, byte severity, decimal latitude, decimal longitude, string? photoPath, CancellationToken ct = default)
        {
            if (ThrowOnCreate)
            {
                throw new InvalidOperationException("Simulated DB failure");
            }

            var id = _reports.Count + 100;
            Seed(id, userId, categoryId, severity, "Registered", latitude, longitude);
            profiles.AddXp(userId, 10);
            return Task.FromResult(_reports.Last());
        }

        public Task AddConfirmActionAsync(int userId, int reportId, CancellationToken ct = default) =>
            AddVoteActionAsync(userId, reportId, "Confirm", ct);

        public Task AddVoteActionAsync(int userId, int reportId, string voteType, CancellationToken ct = default)
        {
            _votes[(userId, reportId)] = voteType;
            var r = _reports.Single(x => x.Id == reportId);
            if (voteType == "Confirm") r.Confirmations++; else r.Denials++;
            r.HeatScore = Math.Max(0, r.Severity * 10 + (r.Confirmations - r.Denials) * 5);
            profiles.AddXp(userId, 2);
            return Task.CompletedTask;
        }

        public Task<bool> HasUserVotedAsync(int userId, int reportId, CancellationToken ct = default) =>
            Task.FromResult(_votes.ContainsKey((userId, reportId)));

        public Task<string?> GetUserVoteAsync(int userId, int reportId, CancellationToken ct = default) =>
            Task.FromResult(_votes.TryGetValue((userId, reportId), out var v) ? v : null);

        public Task AddStatusChangeActionAsync(int authorityUserId, int reportId, string newStatus, string note, CancellationToken ct = default)
        {
            var r = _reports.Single(x => x.Id == reportId);
            r.Status = newStatus;
            r.StatusDate = DateTime.UtcNow;
            _history.Add(new ReportHistoryView
            {
                Id = _nextHistoryId++,
                ReportId = reportId,
                Type = "StatusChange",
                Status = newStatus,
                Note = note,
                CreatedAt = DateTime.UtcNow,
                InstitutionName = "Primăria Test"
            });
            return Task.CompletedTask;
        }

        public Task<List<ReportHistoryView>> GetHistoryAsync(int reportId, CancellationToken ct = default) =>
            Task.FromResult(_history.Where(h => h.ReportId == reportId).OrderBy(h => h.Id).ToList());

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
