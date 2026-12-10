namespace CityHero.DTOs.Reports;

public record DuplicateWarningResponse(
    string Code,
    string Message,
    NearbyReportDto NearbyReport);
