namespace CityHero.DTOs.Reports;

public record PagedReportsDto(
    List<ReportDto> Items,
    int TotalCount,
    int Page,
    int PageSize,
    int TotalPages);
