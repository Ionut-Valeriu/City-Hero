using CityHero.DTOs.Admin;

namespace CityHero.Services;

public interface IAdminMemberService
{
    Task<List<InstitutionMemberDto>> GetMembersAsync(string? status, CancellationToken ct = default);
    Task<InstitutionMemberDto?> ReviewMemberAsync(
        int userId,
        bool approved,
        List<int>? zoneIds = null,
        List<int>? categoryIds = null,
        CancellationToken ct = default);
    Task<InstitutionMemberDto> UpdateCoverageAsync(
        int userId,
        List<int> zoneIds,
        List<int> categoryIds,
        CancellationToken ct = default);
}
