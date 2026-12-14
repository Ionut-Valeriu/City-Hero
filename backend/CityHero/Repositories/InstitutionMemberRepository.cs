using CityHero.Data;
using CityHero.Data.Entities;
using Microsoft.EntityFrameworkCore;

namespace CityHero.Repositories;

public class InstitutionMemberRepository(CityHeroDbContext dbContext) : IInstitutionMemberRepository
{
    public Task<List<InstitutionMember>> GetMembersAsync(string? status, CancellationToken ct = default)
    {
        IQueryable<InstitutionMember> query = dbContext.InstitutionMembers
            .AsNoTracking()
            .Include(m => m.User)
            .Include(m => m.Institution)
                .ThenInclude(i => i.InstitutionZones)
                    .ThenInclude(iz => iz.Zone)
            .Include(m => m.Institution)
                .ThenInclude(i => i.InstitutionCategories)
                    .ThenInclude(ic => ic.Category);

        query = status?.Trim().ToLowerInvariant() switch
        {
            "pending" => query.Where(m => m.ApprovedAt == null),
            "approved" => query.Where(m => m.ApprovedAt != null),
            _ => query
        };

        return query
            .OrderBy(m => m.ApprovedAt != null)
            .ThenByDescending(m => m.User.CreatedAt)
            .ToListAsync(ct);
    }

    public Task<InstitutionMember?> GetByUserIdAsync(int userId, CancellationToken ct = default)
    {
        return dbContext.InstitutionMembers
            .Include(m => m.User)
            .Include(m => m.Institution)
                .ThenInclude(i => i.InstitutionZones)
                    .ThenInclude(iz => iz.Zone)
            .Include(m => m.Institution)
                .ThenInclude(i => i.InstitutionCategories)
                    .ThenInclude(ic => ic.Category)
            .FirstOrDefaultAsync(m => m.UserId == userId, ct);
    }

    public async Task<InstitutionMember> ApproveAsync(
        InstitutionMember member,
        DateTime approvedAt,
        CancellationToken ct = default)
    {
        member.ApprovedAt = approvedAt;
        await dbContext.SaveChangesAsync(ct);
        return member;
    }

    public async Task RejectPendingAsync(InstitutionMember member, CancellationToken ct = default)
    {
        await using var tx = await dbContext.Database.BeginTransactionAsync(ct);

        var user = member.User;
        var institutionId = member.InstitutionId;

        dbContext.InstitutionMembers.Remove(member);
        await dbContext.SaveChangesAsync(ct);

        dbContext.Users.Remove(user);
        await dbContext.SaveChangesAsync(ct);

        var hasOtherMembers = await dbContext.InstitutionMembers
            .AnyAsync(m => m.InstitutionId == institutionId, ct);
        if (!hasOtherMembers)
        {
            var institution = await dbContext.Institutions.FindAsync([institutionId], ct);
            if (institution is not null)
            {
                dbContext.Institutions.Remove(institution);
                await dbContext.SaveChangesAsync(ct);
            }
        }

        await tx.CommitAsync(ct);
    }
}
