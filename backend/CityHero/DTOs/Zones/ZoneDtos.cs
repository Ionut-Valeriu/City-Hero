namespace CityHero.DTOs.Zones;

public record CoverageZoneDto(
    int Id,
    string Code,
    string Name,
    string City,
    bool IsCityWide,
    List<double[]> Polygon);

public record ReportRoutingPreviewDto(
    int? ZoneId,
    string? ZoneCode,
    string? ZoneName,
    bool HasRegisteredAuthority,
    string? AssignedInstitutionName,
    string? FallbackInstitutionName,
    string? FallbackEmail);

public record AuthorityCoverageDto(
    int InstitutionId,
    string InstitutionName,
    List<int> ZoneIds,
    List<string> ZoneNames,
    List<int> CategoryIds,
    List<string> CategoryNames,
    bool CoversAllZones,
    bool CoversAllCategories);

public record ReportEmailDispatchDto(
    string ZoneName,
    string RecipientInstitution,
    string RecipientEmail,
    string Status,
    DateTime SentAt);
