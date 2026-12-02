using CityHero.Data.Entities;
using CityHero.DTOs.Admin;
using CityHero.Exceptions;
using CityHero.Repositories;

namespace CityHero.Services;

public class AdminMemberService(IInstitutionMemberRepository memberRepository) : IAdminMemberService
{
    public async Task<List<InstitutionMemberDto>> GetMembersAsync(string? status, CancellationToken ct = default)
    {
        var members = await memberRepository.GetMembersAsync(status, ct);
        return members.Select(ToDto).ToList();
    }

    public async Task<InstitutionMemberDto?> ReviewMemberAsync(int userId, bool approved, CancellationToken ct = default)
    {
        var member = await memberRepository.GetByUserIdAsync(userId, ct)
            ?? throw new ApiException(
                StatusCodes.Status404NotFound,
                "NOT_FOUND",
                "Cererea de cont instituțional nu a fost găsită.");

        if (approved)
        {
            if (member.ApprovedAt is null)
            {
                member = await memberRepository.ApproveAsync(member, DateTime.UtcNow, ct);
            }

            return ToDto(member);
        }

        if (member.ApprovedAt is not null)
        {
            throw new ApiException(
                StatusCodes.Status409Conflict,
                "ALREADY_APPROVED",
                "Un cont instituțional deja aprobat nu poate fi respins.");
        }

        await memberRepository.RejectPendingAsync(member, ct);
        return null;
    }

    private static InstitutionMemberDto ToDto(InstitutionMember member) =>
        new(
            member.UserId,
            member.User.FullName,
            member.User.Email,
            member.InstitutionId,
            member.Institution.Name,
            member.Institution.FiscalCode,
            member.User.CreatedAt,
            member.ApprovedAt);
}
