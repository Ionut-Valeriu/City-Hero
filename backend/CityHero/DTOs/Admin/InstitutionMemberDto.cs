namespace CityHero.DTOs.Admin;

public record InstitutionMemberDto(
    int UserId,
    string FullName,
    string Email,
    int InstitutionId,
    string InstitutionName,
    string FiscalCode,
    DateTime CreatedAt,
    DateTime? ApprovedAt,
    List<int>? ZoneIds = null,
    List<string>? ZoneNames = null,
    List<int>? CategoryIds = null,
    List<string>? CategoryNames = null);
