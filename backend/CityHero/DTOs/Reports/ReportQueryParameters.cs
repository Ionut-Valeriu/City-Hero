namespace CityHero.DTOs.Reports;

public record ReportQueryParameters(
    string? Search = null,
    int? CategoryId = null,
    string? Status = null,
    bool HideResolved = false,
    string? Sort = "newest",
    int? Page = null,
    int? PageSize = null);
