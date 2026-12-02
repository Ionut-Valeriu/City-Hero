using CityHero.Data.Entities;

namespace CityHero.Repositories;

public interface IInstitutionMemberRepository
{
    Task<List<InstitutionMember>> GetMembersAsync(string? status, CancellationToken ct = default);
    Task<InstitutionMember?> GetByUserIdAsync(int userId, CancellationToken ct = default);
    Task<InstitutionMember> ApproveAsync(InstitutionMember member, DateTime approvedAt, CancellationToken ct = default);
    Task RejectPendingAsync(InstitutionMember member, CancellationToken ct = default);
}
