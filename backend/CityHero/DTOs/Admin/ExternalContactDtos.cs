namespace CityHero.DTOs.Admin;

public record ExternalAuthorityContactDto(
    int Id,
    int ZoneId,
    string ZoneName,
    int? CategoryId,
    string? CategoryName,
    string InstitutionName,
    string Email);

public record UpsertExternalContactRequest(
    int ZoneId,
    int? CategoryId,
    string InstitutionName,
    string Email);
