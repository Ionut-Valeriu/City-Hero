using CityHero.DTOs.Admin;

namespace CityHero.Services;

public interface IAdminMemberService
{
    Task<List<InstitutionMemberDto>> GetMembersAsync(string? status, CancellationToken ct = default);
    Task<InstitutionMemberDto?> ReviewMemberAsync(int userId, bool approved, CancellationToken ct = default);
}
