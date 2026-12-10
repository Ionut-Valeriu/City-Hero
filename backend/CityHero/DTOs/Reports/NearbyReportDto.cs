namespace CityHero.DTOs.Reports;

public record NearbyReportDto(
    ReportDto Report,
    double DistanceMeters);
