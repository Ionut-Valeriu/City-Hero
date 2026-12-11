namespace CityHero.DTOs.Authority;

public record UpdateReportStatusRequest(
    string NewStatus,
    string Note);
