using CityHero.Data.Entities;
using CityHero.DTOs.Admin;
using CityHero.Exceptions;
using CityHero.Repositories;

namespace CityHero.Services;

public class AdminMemberService(
    IInstitutionMemberRepository memberRepository,
    IAuthorityRoutingService? routingService = null) : IAdminMemberService
{
    public async Task<List<InstitutionMemberDto>> GetMembersAsync(string? status, CancellationToken ct = default)
    {
        var members = await memberRepository.GetMembersAsync(status, ct);
        return members.Select(ToDto).ToList();
    }

    public async Task<InstitutionMemberDto?> ReviewMemberAsync(
        int userId,
        bool approved,
        List<int>? zoneIds = null,
        List<int>? categoryIds = null,
        CancellationToken ct = default)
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

            if (routingService is not null && (zoneIds is not null || categoryIds is not null))
            {
                await routingService.UpdateInstitutionCoverageAsync(member.InstitutionId, zoneIds, categoryIds, ct);
                member = await memberRepository.GetByUserIdAsync(userId, ct) ?? member;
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

    public async Task<InstitutionMemberDto> UpdateCoverageAsync(
        int userId,
        List<int> zoneIds,
        List<int> categoryIds,
        CancellationToken ct = default)
    {
        var member = await memberRepository.GetByUserIdAsync(userId, ct)
            ?? throw new ApiException(
                StatusCodes.Status404NotFound,
                "NOT_FOUND",
                "Contul instituțional nu a fost găsit.");

        if (routingService is not null)
        {
            await routingService.UpdateInstitutionCoverageAsync(member.InstitutionId, zoneIds, categoryIds, ct);
            member = await memberRepository.GetByUserIdAsync(userId, ct) ?? member;
        }

        return ToDto(member);
    }

    private static InstitutionMemberDto ToDto(InstitutionMember member)
    {
        var zones = member.Institution.InstitutionZones
            .Where(iz => iz.Zone is not null)
            .OrderBy(iz => iz.ZoneId)
            .ToList();
        var categories = member.Institution.InstitutionCategories
            .Where(ic => ic.Category is not null)
            .OrderBy(ic => ic.CategoryId)
            .ToList();

        return new InstitutionMemberDto(
            member.UserId,
            member.User.FullName,
            member.User.Email,
            member.InstitutionId,
            member.Institution.Name,
            member.Institution.FiscalCode,
            member.User.CreatedAt,
            member.ApprovedAt,
            zones.Select(iz => iz.ZoneId).ToList(),
            zones.Select(iz => iz.Zone.Name).ToList(),
            categories.Select(ic => ic.CategoryId).ToList(),
            categories.Select(ic => ic.Category.Name).ToList());
    }
}
