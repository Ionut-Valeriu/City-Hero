using System.Data;
using CityHero.Data;
using CityHero.Data.Entities;
using CityHero.Data.Views;
using CityHero.DTOs.Reports;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;

namespace CityHero.Repositories;

public class ReportRepository(CityHeroDbContext dbContext) : IReportRepository
{
    private static readonly string[] OpenStatuses = ["Registered", "InReview", "InProgress"];

    public Task<List<ReportDetailView>> GetOpenByCategoryAsync(int categoryId, CancellationToken ct = default)
    {
        return dbContext.ReportDetails
            .AsNoTracking()
            .Where(r => r.CategoryId == categoryId && OpenStatuses.Contains(r.Status))
            .ToListAsync(ct);
    }

    public async Task<ReportDetailView> CreateReportAsync(
        int userId,
        int categoryId,
        string description,
        byte severity,
        decimal latitude,
        decimal longitude,
        string? photoPath,
        CancellationToken ct = default)
    {
        var reportIdParam = new SqlParameter("@ReportId", SqlDbType.Int)
        {
            Direction = ParameterDirection.Output
        };

        await dbContext.Database.ExecuteSqlRawAsync(
            "EXEC usp_CreateReport @UserId, @CategoryId, @Description, @Severity, @Latitude, @Longitude, @PhotoPath, @ReportId OUTPUT",
            [
                new SqlParameter("@UserId", SqlDbType.Int) { Value = userId },
                new SqlParameter("@CategoryId", SqlDbType.Int) { Value = categoryId },
                new SqlParameter("@Description", SqlDbType.NVarChar, 500) { Value = description },
                new SqlParameter("@Severity", SqlDbType.TinyInt) { Value = severity },
                new SqlParameter("@Latitude", SqlDbType.Decimal) { Precision = 9, Scale = 6, Value = latitude },
                new SqlParameter("@Longitude", SqlDbType.Decimal) { Precision = 9, Scale = 6, Value = longitude },
                new SqlParameter("@PhotoPath", SqlDbType.NVarChar, 255) { Value = (object?)photoPath ?? DBNull.Value },
                reportIdParam
            ],
            ct);

        var reportId = (int)reportIdParam.Value!;
        return (await GetByIdAsync(reportId, ct))!;
    }

    public Task AddConfirmActionAsync(int userId, int reportId, CancellationToken ct = default) =>
        AddVoteActionAsync(userId, reportId, "Confirm", ct);

    public async Task AddVoteActionAsync(int userId, int reportId, string voteType, CancellationToken ct = default)
    {
        dbContext.Actions.Add(new ReportAction
        {
            UserId = userId,
            ReportId = reportId,
            Type = voteType
        });
        await dbContext.SaveChangesAsync(ct);
    }

    public Task<bool> HasUserVotedAsync(int userId, int reportId, CancellationToken ct = default)
    {
        return dbContext.Actions.AnyAsync(
            a => a.UserId == userId && a.ReportId == reportId && (a.Type == "Confirm" || a.Type == "Deny"),
            ct);
    }

    public Task<string?> GetUserVoteAsync(int userId, int reportId, CancellationToken ct = default)
    {
        return dbContext.Actions
            .AsNoTracking()
            .Where(a => a.UserId == userId && a.ReportId == reportId && (a.Type == "Confirm" || a.Type == "Deny"))
            .Select(a => a.Type)
            .FirstOrDefaultAsync(ct);
    }

    public async Task AddStatusChangeActionAsync(
        int authorityUserId,
        int reportId,
        string newStatus,
        string note,
        CancellationToken ct = default)
    {
        dbContext.Actions.Add(new ReportAction
        {
            UserId = authorityUserId,
            ReportId = reportId,
            Type = "StatusChange",
            NewStatus = newStatus,
            Note = note
        });
        await dbContext.SaveChangesAsync(ct);
    }

    public Task<List<ReportHistoryView>> GetHistoryAsync(int reportId, CancellationToken ct = default)
    {
        return dbContext.ReportHistory
            .AsNoTracking()
            .Where(h => h.ReportId == reportId)
            .OrderBy(h => h.Id)
            .ToListAsync(ct);
    }

    public Task<List<ReportDetailView>> QueryAsync(ReportQueryParameters query, CancellationToken ct = default)
    {
        var q = ApplyFilters(query);

        var sort = query.Sort?.Trim().ToLowerInvariant();
        q = sort switch
        {
            "heat" or "heat_desc" => q.OrderByDescending(r => r.HeatScore)
                .ThenByDescending(r => r.CreatedAt)
                .ThenByDescending(r => r.Id),
            "heat_asc" => q.OrderBy(r => r.HeatScore)
                .ThenByDescending(r => r.CreatedAt)
                .ThenByDescending(r => r.Id),
            "oldest" => q.OrderBy(r => r.CreatedAt).ThenBy(r => r.Id),
            _ => q.OrderByDescending(r => r.CreatedAt).ThenByDescending(r => r.Id)
        };

        if (query.Page.HasValue || query.PageSize.HasValue)
        {
            var page = Math.Max(1, query.Page ?? 1);
            var pageSize = Math.Clamp(query.PageSize ?? 20, 1, 100);
            q = q.Skip((page - 1) * pageSize).Take(pageSize);
        }

        return q.ToListAsync(ct);
    }

    public Task<int> CountAsync(ReportQueryParameters query, CancellationToken ct = default) =>
        ApplyFilters(query).CountAsync(ct);

    public Task<ReportDetailView?> GetByIdAsync(int reportId, CancellationToken ct = default)
    {
        return dbContext.ReportDetails
            .AsNoTracking()
            .FirstOrDefaultAsync(r => r.Id == reportId && r.Status != "Deleted", ct);
    }

    public Task<List<ReportDetailView>> GetByAuthorAsync(int authorId, CancellationToken ct = default)
    {
        return dbContext.ReportDetails
            .AsNoTracking()
            .Where(r => r.AuthorId == authorId && r.Status != "Deleted")
            .OrderByDescending(r => r.CreatedAt)
            .ThenByDescending(r => r.Id)
            .ToListAsync(ct);
    }

    private IQueryable<ReportDetailView> ApplyFilters(ReportQueryParameters query)
    {
        IQueryable<ReportDetailView> q = dbContext.ReportDetails
            .AsNoTracking()
            .Where(r => r.Status != "Deleted");

        if (!string.IsNullOrWhiteSpace(query.Search))
        {
            var term = query.Search.Trim()
                .Replace("[", "[[]")
                .Replace("%", "[%]")
                .Replace("_", "[_]");
            var pattern = $"%{term}%";
            q = q.Where(r =>
                EF.Functions.Like(EF.Functions.Collate(r.Description, "Latin1_General_100_CI_AI"), pattern) ||
                EF.Functions.Like(EF.Functions.Collate(r.CategoryName, "Latin1_General_100_CI_AI"), pattern));
        }

        if (query.CategoryId.HasValue)
        {
            q = q.Where(r => r.CategoryId == query.CategoryId.Value);
        }

        if (!string.IsNullOrWhiteSpace(query.Status))
        {
            var status = query.Status.Trim();
            q = q.Where(r => r.Status == status);
        }

        if (query.HideResolved)
        {
            q = q.Where(r => r.Status != "Resolved");
        }

        return q;
    }
}
