using CityHero.DTOs.Reports;

namespace CityHero.DTOs.Authority;

public record UpdateReportStatusResponse(
    string Message,
    ReportDetailsDto Report);
