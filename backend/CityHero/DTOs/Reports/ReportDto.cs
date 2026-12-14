namespace CityHero.DTOs.Reports;

/// Public GDPR-anonymous report DTO (never exposes reporter AuthorId, FullName, or Email).
public record ReportDto(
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
    string? ZoneName = null,
    string? AssignedInstitutionName = null,
    bool DispatchedByEmail = false);
