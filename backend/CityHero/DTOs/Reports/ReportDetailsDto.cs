using CityHero.DTOs.Zones;

namespace CityHero.DTOs.Reports;

public record ReportDetailsDto(
    int Id,
    int CategoryId,
    string CategoryName,
    string Description,
    byte Severity,
    decimal Latitude,
    decimal Longitude,
    string? PhotoPath,
    DateTime CreatedAt,
    string Status,
    DateTime StatusDate,
    int Confirmations,
    int Denials,
    int HeatScore,
    List<ReportHistoryItemDto> History,
    string? LatestAuthorityNote = null,
    string? CurrentUserVote = null,
    bool IsOwnReport = false,
    string? ZoneName = null,
    string? AssignedInstitutionName = null,
    ReportEmailDispatchDto? EmailDispatch = null);
