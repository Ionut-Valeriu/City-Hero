using CityHero.DTOs.Authority;
using CityHero.DTOs.Reports;

namespace CityHero.Services;

public sealed record ReportSubmissionResult(
    int StatusCode,
    CreateReportResponse? SuccessBody = null,
    DuplicateWarningResponse? DuplicateWarning = null);

public interface IReportService
{
    Task<List<CategoryDto>> GetCategoriesAsync(CancellationToken ct = default);
    Task<ReportSubmissionResult> CreateReportAsync(int userId, CreateReportRequest request, CancellationToken ct = default);
    Task<CreateReportResponse> ConfirmReportAsync(int userId, int reportId, CancellationToken ct = default);
    Task<CreateReportResponse> VoteReportAsync(int userId, int reportId, VoteReportRequest request, CancellationToken ct = default);
    Task<UpdateReportStatusResponse> UpdateStatusAsync(int authorityUserId, int reportId, UpdateReportStatusRequest request, CancellationToken ct = default);
    Task<List<ReportDto>> GetReportsAsync(ReportQueryParameters query, CancellationToken ct = default);
    Task<PagedReportsDto> GetPagedReportsAsync(ReportQueryParameters query, CancellationToken ct = default);
    Task<PagedReportsDto> GetAuthorityPagedReportsAsync(int authorityUserId, ReportQueryParameters query, string scope = "assigned", CancellationToken ct = default);
    Task<ReportDto> GetReportByIdAsync(int reportId, CancellationToken ct = default);
    Task<ReportDetailsDto> GetReportDetailsAsync(int reportId, int? callerUserId = null, CancellationToken ct = default);
    Task<List<ReportHistoryItemDto>> GetReportHistoryAsync(int reportId, CancellationToken ct = default);
}
