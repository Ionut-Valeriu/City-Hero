namespace CityHero.DTOs.Reports;

public record ReportHistoryItemDto(
    long Id,
    string Type,
    string Status,
    string? Note,
    DateTime CreatedAt,
    string? InstitutionName);
