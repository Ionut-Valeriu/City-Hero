namespace CityHero.DTOs.Auth;

public record RegisterRequest(
    string AccountType,
    string FullName,
    string Email,
    string Password,
    string? InstitutionName = null,
    string? FiscalCode = null,
    List<int>? RequestedZoneIds = null,
    List<int>? RequestedCategoryIds = null);
