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
    Task<List<ReportDto>> GetReportsAsync(ReportQueryParameters query, CancellationToken ct = default);
    Task<ReportDto> GetReportByIdAsync(int reportId, CancellationToken ct = default);
}
