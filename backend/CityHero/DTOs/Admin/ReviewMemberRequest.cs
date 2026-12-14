namespace CityHero.DTOs.Admin;

public record ReviewMemberRequest(
    bool Approved,
    List<int>? ZoneIds = null,
    List<int>? CategoryIds = null);

public record UpdateInstitutionCoverageRequest(
    List<int> ZoneIds,
    List<int> CategoryIds);
