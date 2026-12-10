namespace CityHero.DTOs.Reports;

public record CreateReportRequest(
    int CategoryId,
    string Description,
    byte Severity,
    decimal Latitude,
    decimal Longitude,
    string? PhotoPath = null,
    bool ForceCreate = false);
