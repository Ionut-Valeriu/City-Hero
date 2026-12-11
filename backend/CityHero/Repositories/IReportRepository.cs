using CityHero.Data.Views;
using CityHero.DTOs.Reports;

namespace CityHero.Repositories;

public interface IReportRepository
{
    Task<List<ReportDetailView>> GetOpenByCategoryAsync(int categoryId, CancellationToken ct = default);
    Task<ReportDetailView> CreateReportAsync(
        int userId,
        int categoryId,
        string description,
        byte severity,
        decimal latitude,
        decimal longitude,
        string? photoPath,
        CancellationToken ct = default);
    Task AddConfirmActionAsync(int userId, int reportId, CancellationToken ct = default);
    Task AddVoteActionAsync(int userId, int reportId, string voteType, CancellationToken ct = default);
    Task<bool> HasUserVotedAsync(int userId, int reportId, CancellationToken ct = default);
    Task<string?> GetUserVoteAsync(int userId, int reportId, CancellationToken ct = default);
    Task AddStatusChangeActionAsync(int authorityUserId, int reportId, string newStatus, string note, CancellationToken ct = default);
    Task<List<ReportHistoryView>> GetHistoryAsync(int reportId, CancellationToken ct = default);
    Task<List<ReportDetailView>> QueryAsync(ReportQueryParameters query, CancellationToken ct = default);
    Task<int> CountAsync(ReportQueryParameters query, CancellationToken ct = default);
    Task<ReportDetailView?> GetByIdAsync(int reportId, CancellationToken ct = default);
    Task<List<ReportDetailView>> GetByAuthorAsync(int authorId, CancellationToken ct = default);
}
