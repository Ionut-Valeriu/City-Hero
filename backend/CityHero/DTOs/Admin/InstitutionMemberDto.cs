namespace CityHero.DTOs.Admin;

public record InstitutionMemberDto(
    int UserId,
    string FullName,
    string Email,
    int InstitutionId,
    string InstitutionName,
    string FiscalCode,
    DateTime CreatedAt,
    DateTime? ApprovedAt);
