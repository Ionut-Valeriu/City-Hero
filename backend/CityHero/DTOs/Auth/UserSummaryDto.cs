namespace CityHero.DTOs.Auth;

public record UserSummaryDto(
    int Id,
    string Role,
    string FullName,
    string Email,
    string? InstitutionName);
