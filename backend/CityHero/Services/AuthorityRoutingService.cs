using System.Globalization;
using System.Net;
using System.Text.RegularExpressions;
using CityHero.Data;
using CityHero.Data.Entities;
using CityHero.Data.Views;
using CityHero.DTOs.Admin;
using CityHero.DTOs.Zones;
using CityHero.Exceptions;
using Microsoft.EntityFrameworkCore;

namespace CityHero.Services;

public interface IAuthorityRoutingService
{
    Task<List<CoverageZoneDto>> GetZonesAsync(CancellationToken ct = default);
    Task<ReportRoutingPreviewDto> ResolveRoutingAsync(decimal latitude, decimal longitude, int? categoryId, CancellationToken ct = default);
    Task<AuthorityCoverageDto> GetAuthorityCoverageAsync(int authorityUserId, CancellationToken ct = default);
    Task UpdateInstitutionCoverageAsync(int institutionId, List<int>? zoneIds, List<int>? categoryIds, CancellationToken ct = default);
    Task SetInitialRequestedCoverageAsync(int institutionId, List<int>? zoneIds, List<int>? categoryIds, CancellationToken ct = default);
    Task<bool> IsReportInAuthorityScopeAsync(int authorityUserId, ReportDetailView report, CancellationToken ct = default);
    Task<List<ReportDetailView>> FilterReportsForAuthorityAsync(int authorityUserId, List<ReportDetailView> reports, CancellationToken ct = default);
    Task<ReportEmailDispatchDto?> DispatchFallbackEmailIfNeededAsync(ReportDetailView report, CancellationToken ct = default);
    Task<Dictionary<int, ReportRoutingSnapshot>> GetRoutingSnapshotsAsync(IEnumerable<ReportDetailView> reports, CancellationToken ct = default);
    Task<List<ExternalAuthorityContactDto>> GetExternalContactsAsync(CancellationToken ct = default);
    Task<ExternalAuthorityContactDto> CreateExternalContactAsync(UpsertExternalContactRequest request, CancellationToken ct = default);
    Task<ExternalAuthorityContactDto> UpdateExternalContactAsync(int id, UpsertExternalContactRequest request, CancellationToken ct = default);
    Task DeleteExternalContactAsync(int id, CancellationToken ct = default);
}

public record ReportRoutingSnapshot(
    string? ZoneName,
    string? AssignedInstitutionName,
    ReportEmailDispatchDto? EmailDispatch);

public class AuthorityRoutingService(
    CityHeroDbContext dbContext,
    IEmailSender emailSender) : IAuthorityRoutingService
{
    public async Task<List<CoverageZoneDto>> GetZonesAsync(CancellationToken ct = default)
    {
        var zones = await dbContext.CoverageZones
            .AsNoTracking()
            .OrderByDescending(z => z.IsCityWide)
            .ThenBy(z => z.Id)
            .ToListAsync(ct);

        return zones
            .Select(z => new CoverageZoneDto(
                z.Id,
                z.Code,
                z.Name,
                z.City,
                z.IsCityWide,
                GeoZoneResolver.ParsePolygon(z.PolygonJson)))
            .ToList();
    }

    public async Task<ReportRoutingPreviewDto> ResolveRoutingAsync(
        decimal latitude,
        decimal longitude,
        int? categoryId,
        CancellationToken ct = default)
    {
        var zones = await dbContext.CoverageZones.AsNoTracking().ToListAsync(ct);
        var detectedZone = GeoZoneResolver.ResolveZone(zones, latitude, longitude);
        if (detectedZone is null)
        {
            return new ReportRoutingPreviewDto(
                ZoneId: null,
                ZoneCode: null,
                ZoneName: null,
                HasRegisteredAuthority: false,
                AssignedInstitutionName: null,
                FallbackInstitutionName: null,
                FallbackEmail: null);
        }

        var cityWideZone = zones.FirstOrDefault(z => z.IsCityWide && z.City == detectedZone.City);

        var approvedInstitutions = await LoadApprovedInstitutionsAsync(ct);
        var matched = MatchBestInstitution(approvedInstitutions, detectedZone, categoryId);

        if (matched is not null)
        {
            return new ReportRoutingPreviewDto(
                ZoneId: detectedZone?.Id,
                ZoneCode: detectedZone?.Code,
                ZoneName: detectedZone?.Name,
                HasRegisteredAuthority: true,
                AssignedInstitutionName: matched.Name,
                FallbackInstitutionName: null,
                FallbackEmail: null);
        }

        var fallback = await ResolveExternalContactAsync(detectedZone?.Id, cityWideZone?.Id, categoryId, ct);
        return new ReportRoutingPreviewDto(
            ZoneId: detectedZone?.Id,
            ZoneCode: detectedZone?.Code,
            ZoneName: detectedZone?.Name,
            HasRegisteredAuthority: false,
            AssignedInstitutionName: null,
            FallbackInstitutionName: fallback?.InstitutionName,
            FallbackEmail: fallback?.Email);
    }

    public async Task<AuthorityCoverageDto> GetAuthorityCoverageAsync(int authorityUserId, CancellationToken ct = default)
    {
        var member = await dbContext.InstitutionMembers
            .AsNoTracking()
            .Include(m => m.Institution)
                .ThenInclude(i => i.InstitutionZones)
                    .ThenInclude(iz => iz.Zone)
            .Include(m => m.Institution)
                .ThenInclude(i => i.InstitutionCategories)
                    .ThenInclude(ic => ic.Category)
            .FirstOrDefaultAsync(m => m.UserId == authorityUserId, ct)
            ?? throw new ApiException(
                StatusCodes.Status404NotFound,
                "NOT_FOUND",
                "Contul instituțional nu a fost găsit.");

        var inst = member.Institution;
        var zones = inst.InstitutionZones.Select(iz => iz.Zone).OrderBy(z => z.Id).ToList();
        var cats = inst.InstitutionCategories.Select(ic => ic.Category).OrderBy(c => c.Id).ToList();

        var coversAllZones = zones.Count == 0 || zones.Any(z => z.IsCityWide);
        var coversAllCategories = cats.Count == 0;

        return new AuthorityCoverageDto(
            inst.Id,
            inst.Name,
            zones.Select(z => z.Id).ToList(),
            zones.Select(z => z.Name).ToList(),
            cats.Select(c => c.Id).ToList(),
            cats.Select(c => c.Name).ToList(),
            coversAllZones,
            coversAllCategories);
    }

    public async Task UpdateInstitutionCoverageAsync(
        int institutionId,
        List<int>? zoneIds,
        List<int>? categoryIds,
        CancellationToken ct = default)
    {
        var institutionExists = await dbContext.Institutions.AnyAsync(i => i.Id == institutionId, ct);
        if (!institutionExists)
        {
            throw new ApiException(StatusCodes.Status404NotFound, "NOT_FOUND", "Instituția nu a fost găsită.");
        }

        if (zoneIds is not null)
        {
            var distinctZones = zoneIds.Distinct().ToList();
            if (distinctZones.Count > 0)
            {
                var validCount = await dbContext.CoverageZones.CountAsync(z => distinctZones.Contains(z.Id), ct);
                if (validCount != distinctZones.Count)
                {
                    throw new ApiException(StatusCodes.Status400BadRequest, "VALIDATION_ERROR", "Una sau mai multe zone selectate nu există.");
                }
            }

            var existingZones = await dbContext.InstitutionZones
                .Where(iz => iz.InstitutionId == institutionId)
                .ToListAsync(ct);
            dbContext.InstitutionZones.RemoveRange(existingZones);

            foreach (var zId in distinctZones)
            {
                dbContext.InstitutionZones.Add(new InstitutionZone { InstitutionId = institutionId, ZoneId = zId });
            }
        }

        if (categoryIds is not null)
        {
            var distinctCats = categoryIds.Distinct().ToList();
            if (distinctCats.Count > 0)
            {
                var validCount = await dbContext.Categories.CountAsync(c => distinctCats.Contains(c.Id), ct);
                if (validCount != distinctCats.Count)
                {
                    throw new ApiException(StatusCodes.Status400BadRequest, "VALIDATION_ERROR", "Una sau mai multe categorii selectate nu există.");
                }
            }

            var existingCats = await dbContext.InstitutionCategories
                .Where(ic => ic.InstitutionId == institutionId)
                .ToListAsync(ct);
            dbContext.InstitutionCategories.RemoveRange(existingCats);

            foreach (var cId in distinctCats)
            {
                dbContext.InstitutionCategories.Add(new InstitutionCategory { InstitutionId = institutionId, CategoryId = cId });
            }
        }

        await dbContext.SaveChangesAsync(ct);
    }

    public async Task SetInitialRequestedCoverageAsync(
        int institutionId,
        List<int>? zoneIds,
        List<int>? categoryIds,
        CancellationToken ct = default)
    {
        var hasApprovedMember = await dbContext.InstitutionMembers
            .AnyAsync(m => m.InstitutionId == institutionId && m.ApprovedAt != null, ct);
        if (hasApprovedMember)
        {
            return;
        }

        await UpdateInstitutionCoverageAsync(institutionId, zoneIds, categoryIds, ct);
    }

    public async Task<bool> IsReportInAuthorityScopeAsync(
        int authorityUserId,
        ReportDetailView report,
        CancellationToken ct = default)
    {
        var filtered = await FilterReportsForAuthorityAsync(authorityUserId, [report], ct);
        return filtered.Count > 0;
    }

    public async Task<List<ReportDetailView>> FilterReportsForAuthorityAsync(
        int authorityUserId,
        List<ReportDetailView> reports,
        CancellationToken ct = default)
    {
        if (reports.Count == 0)
        {
            return reports;
        }

        var coverage = await GetAuthorityCoverageAsync(authorityUserId, ct);
        if (coverage.CoversAllZones && coverage.CoversAllCategories)
        {
            return reports;
        }

        var zones = await dbContext.CoverageZones.AsNoTracking().ToListAsync(ct);
        var zoneIdSet = coverage.ZoneIds.ToHashSet();
        var catIdSet = coverage.CategoryIds.ToHashSet();

        var result = new List<ReportDetailView>(reports.Count);
        foreach (var r in reports)
        {
            if (!coverage.CoversAllCategories && !catIdSet.Contains(r.CategoryId))
            {
                continue;
            }

            if (!coverage.CoversAllZones)
            {
                var detected = GeoZoneResolver.ResolveZone(zones, r.Latitude, r.Longitude);
                if (detected is null || !zoneIdSet.Contains(detected.Id))
                {
                    continue;
                }
            }

            result.Add(r);
        }

        return result;
    }

    public async Task<ReportEmailDispatchDto?> DispatchFallbackEmailIfNeededAsync(
        ReportDetailView report,
        CancellationToken ct = default)
    {
        var routing = await ResolveRoutingAsync(report.Latitude, report.Longitude, report.CategoryId, ct);
        if (routing.HasRegisteredAuthority || string.IsNullOrWhiteSpace(routing.FallbackEmail))
        {
            return null;
        }

        var existing = await dbContext.ReportEmailDispatches
            .AsNoTracking()
            .FirstOrDefaultAsync(d => d.ReportId == report.Id && d.RecipientEmail == routing.FallbackEmail, ct);
        if (existing is not null)
        {
            return ToDispatchDto(existing);
        }

        var zoneLabel = routing.ZoneName ?? "București";
        var recipientInstitution = routing.FallbackInstitutionName ?? "Autoritate locală";
        var subject = $"[CityHero] Sesizare #{report.Id} — {report.CategoryName} ({zoneLabel})";
        var latStr = report.Latitude.ToString("F6", CultureInfo.InvariantCulture);
        var lonStr = report.Longitude.ToString("F6", CultureInfo.InvariantCulture);
        var mapLink = $"https://www.openstreetmap.org/?mlat={latStr}&mlon={lonStr}#map=17/{latStr}/{lonStr}";

        var htmlBody = $"""
            <html>
            <body style="font-family: Arial, sans-serif; color: #1f2933; line-height: 1.5;">
              <h2 style="color: #1B6E42;">Sesizare nouă din comunitatea CityHero (#{report.Id})</h2>
              <p>Această sesizare a fost transmisă automat către <strong>{WebUtility.HtmlEncode(recipientInstitution)}</strong> deoarece instituția nu are încă un cont activ în platforma CityHero pentru zona <strong>{WebUtility.HtmlEncode(zoneLabel)}</strong>.</p>
              <table style="border-collapse: collapse; width: 100%; max-width: 600px;">
                <tr><td style="padding: 6px; font-weight: bold;">Categorie:</td><td style="padding: 6px;">{WebUtility.HtmlEncode(report.CategoryName)}</td></tr>
                <tr><td style="padding: 6px; font-weight: bold;">Zonă / Sector:</td><td style="padding: 6px;">{WebUtility.HtmlEncode(zoneLabel)}</td></tr>
                <tr><td style="padding: 6px; font-weight: bold;">Gravitate:</td><td style="padding: 6px;">{report.Severity}/5</td></tr>
                <tr><td style="padding: 6px; font-weight: bold;">Coordonate GPS:</td><td style="padding: 6px;"><a href="{mapLink}">{latStr}, {lonStr}</a></td></tr>
                <tr><td style="padding: 6px; font-weight: bold;">Descriere:</td><td style="padding: 6px;">{WebUtility.HtmlEncode(report.Description)}</td></tr>
              </table>
              <p style="margin-top: 16px; font-size: 12px; color: #52606d;">Notă GDPR: Identitatea cetățeanului raportor este protejată și nu este inclusă în această notificare.</p>
            </body>
            </html>
            """;

        var sendResult = await emailSender.SendAsync(routing.FallbackEmail, subject, htmlBody, ct);

        var dispatch = new ReportEmailDispatch
        {
            ReportId = report.Id,
            ZoneName = zoneLabel,
            RecipientInstitution = recipientInstitution,
            RecipientEmail = routing.FallbackEmail,
            Status = sendResult.Status,
            SentAt = DateTime.UtcNow,
            ErrorMessage = sendResult.ErrorMessage
        };

        dbContext.ReportEmailDispatches.Add(dispatch);
        await dbContext.SaveChangesAsync(ct);

        return ToDispatchDto(dispatch);
    }

    public async Task<Dictionary<int, ReportRoutingSnapshot>> GetRoutingSnapshotsAsync(
        IEnumerable<ReportDetailView> reports,
        CancellationToken ct = default)
    {
        var list = reports.ToList();
        if (list.Count == 0)
        {
            return [];
        }

        var zones = await dbContext.CoverageZones.AsNoTracking().ToListAsync(ct);
        var approvedInstitutions = await LoadApprovedInstitutionsAsync(ct);
        var reportIds = list.Select(r => r.Id).Distinct().ToList();

        var dispatches = await dbContext.ReportEmailDispatches
            .AsNoTracking()
            .Where(d => reportIds.Contains(d.ReportId))
            .OrderByDescending(d => d.SentAt)
            .ToListAsync(ct);

        var dispatchByReport = dispatches
            .GroupBy(d => d.ReportId)
            .ToDictionary(g => g.Key, g => ToDispatchDto(g.First()));

        var map = new Dictionary<int, ReportRoutingSnapshot>(list.Count);
        foreach (var r in list)
        {
            var detectedZone = GeoZoneResolver.ResolveZone(zones, r.Latitude, r.Longitude);
            var matched = MatchBestInstitution(approvedInstitutions, detectedZone, r.CategoryId);
            dispatchByReport.TryGetValue(r.Id, out var dispatch);

            map[r.Id] = new ReportRoutingSnapshot(
                ZoneName: detectedZone?.Name,
                AssignedInstitutionName: matched?.Name,
                EmailDispatch: dispatch);
        }

        return map;
    }

    private sealed record ApprovedInstitutionScope(
        int Id,
        string Name,
        HashSet<int> ZoneIds,
        bool HasCityWideZone,
        HashSet<int> CategoryIds)
    {
        public bool CoversAllZones => ZoneIds.Count == 0 || HasCityWideZone;
        public bool CoversAllCategories => CategoryIds.Count == 0;
    }

    private async Task<List<ApprovedInstitutionScope>> LoadApprovedInstitutionsAsync(CancellationToken ct)
    {
        var institutions = await dbContext.Institutions
            .AsNoTracking()
            .Where(i => i.Members.Any(m => m.ApprovedAt != null))
            .Include(i => i.InstitutionZones)
                .ThenInclude(iz => iz.Zone)
            .Include(i => i.InstitutionCategories)
            .ToListAsync(ct);

        return institutions
            .Select(i => new ApprovedInstitutionScope(
                i.Id,
                i.Name,
                i.InstitutionZones.Select(iz => iz.ZoneId).ToHashSet(),
                i.InstitutionZones.Any(iz => iz.Zone.IsCityWide),
                i.InstitutionCategories.Select(ic => ic.CategoryId).ToHashSet()))
            .ToList();
    }

    private static ApprovedInstitutionScope? MatchBestInstitution(
        List<ApprovedInstitutionScope> institutions,
        CoverageZone? detectedZone,
        int? categoryId)
    {
        if (detectedZone is null)
        {
            return null;
        }

        ApprovedInstitutionScope? best = null;
        var bestScore = -1;

        foreach (var inst in institutions)
        {
            var zoneMatchScore = 0;
            if (detectedZone is not null && !detectedZone.IsCityWide && inst.ZoneIds.Contains(detectedZone.Id))
            {
                zoneMatchScore = 20; // exact sector match
            }
            else if (inst.CoversAllZones)
            {
                zoneMatchScore = 10; // city-wide or unrestricted institution
            }
            else
            {
                continue;
            }

            var categoryMatchScore = 0;
            if (categoryId.HasValue && inst.CategoryIds.Contains(categoryId.Value))
            {
                categoryMatchScore = 6; // explicit category match
            }
            else if (inst.CoversAllCategories)
            {
                categoryMatchScore = 3; // covers all categories
            }
            else
            {
                continue;
            }

            var score = zoneMatchScore + categoryMatchScore;
            if (score > bestScore)
            {
                bestScore = score;
                best = inst;
            }
        }

        return best;
    }

    private async Task<ExternalAuthorityContact?> ResolveExternalContactAsync(
        int? detectedZoneId,
        int? cityWideZoneId,
        int? categoryId,
        CancellationToken ct)
    {
        var contacts = await dbContext.ExternalAuthorityContacts
            .AsNoTracking()
            .ToListAsync(ct);

        // Priority: (exact zone + exact category) > (exact zone + any category) > (city-wide + exact category) > (city-wide + any category)
        if (detectedZoneId.HasValue && categoryId.HasValue)
        {
            var exact = contacts.FirstOrDefault(c => c.ZoneId == detectedZoneId.Value && c.CategoryId == categoryId.Value);
            if (exact is not null) return exact;
        }

        if (detectedZoneId.HasValue)
        {
            var zoneGeneral = contacts.FirstOrDefault(c => c.ZoneId == detectedZoneId.Value && c.CategoryId == null);
            if (zoneGeneral is not null) return zoneGeneral;
        }

        if (cityWideZoneId.HasValue && categoryId.HasValue)
        {
            var cityCat = contacts.FirstOrDefault(c => c.ZoneId == cityWideZoneId.Value && c.CategoryId == categoryId.Value);
            if (cityCat is not null) return cityCat;
        }

        if (cityWideZoneId.HasValue)
        {
            var cityGeneral = contacts.FirstOrDefault(c => c.ZoneId == cityWideZoneId.Value && c.CategoryId == null);
            if (cityGeneral is not null) return cityGeneral;
        }

        return null;
    }

    public async Task<List<ExternalAuthorityContactDto>> GetExternalContactsAsync(CancellationToken ct = default)
    {
        var items = await dbContext.ExternalAuthorityContacts
            .AsNoTracking()
            .Include(c => c.Zone)
            .Include(c => c.Category)
            .OrderBy(c => c.Zone.IsCityWide)
            .ThenBy(c => c.ZoneId)
            .ThenBy(c => c.CategoryId.HasValue)
            .ThenBy(c => c.InstitutionName)
            .ToListAsync(ct);

        return items.Select(ToExternalContactDto).ToList();
    }

    public async Task<ExternalAuthorityContactDto> CreateExternalContactAsync(
        UpsertExternalContactRequest request,
        CancellationToken ct = default)
    {
        var (institutionName, email) = await ValidateExternalContactRequestAsync(request, excludeId: null, ct);

        var entity = new ExternalAuthorityContact
        {
            ZoneId = request.ZoneId,
            CategoryId = request.CategoryId,
            InstitutionName = institutionName,
            Email = email
        };

        dbContext.ExternalAuthorityContacts.Add(entity);
        await dbContext.SaveChangesAsync(ct);

        return await LoadExternalContactDtoAsync(entity.Id, ct);
    }

    public async Task<ExternalAuthorityContactDto> UpdateExternalContactAsync(
        int id,
        UpsertExternalContactRequest request,
        CancellationToken ct = default)
    {
        var entity = await dbContext.ExternalAuthorityContacts.FirstOrDefaultAsync(c => c.Id == id, ct)
            ?? throw new ApiException(
                StatusCodes.Status404NotFound,
                "NOT_FOUND",
                "Contactul instituțional nu a fost găsit.");

        var (institutionName, email) = await ValidateExternalContactRequestAsync(request, excludeId: id, ct);

        entity.ZoneId = request.ZoneId;
        entity.CategoryId = request.CategoryId;
        entity.InstitutionName = institutionName;
        entity.Email = email;

        await dbContext.SaveChangesAsync(ct);

        return await LoadExternalContactDtoAsync(entity.Id, ct);
    }

    public async Task DeleteExternalContactAsync(int id, CancellationToken ct = default)
    {
        var entity = await dbContext.ExternalAuthorityContacts.FirstOrDefaultAsync(c => c.Id == id, ct)
            ?? throw new ApiException(
                StatusCodes.Status404NotFound,
                "NOT_FOUND",
                "Contactul instituțional nu a fost găsit.");

        dbContext.ExternalAuthorityContacts.Remove(entity);
        await dbContext.SaveChangesAsync(ct);
    }

    private async Task<(string InstitutionName, string Email)> ValidateExternalContactRequestAsync(
        UpsertExternalContactRequest request,
        int? excludeId,
        CancellationToken ct)
    {
        var errors = new Dictionary<string, string[]>();
        var institutionName = request.InstitutionName?.Trim() ?? string.Empty;
        var email = request.Email?.Trim().ToLowerInvariant() ?? string.Empty;

        if (string.IsNullOrWhiteSpace(institutionName) || institutionName.Length > 150)
        {
            errors["institutionName"] = ["Numele instituției este obligatoriu (maxim 150 de caractere)."];
        }

        if (string.IsNullOrWhiteSpace(email) || email.Length > 150 ||
            !Regex.IsMatch(email, @"^[^@\s]+@[^@\s]+\.[^@\s]+$"))
        {
            errors["email"] = ["Introduceți o adresă de email validă (maxim 150 de caractere)."];
        }

        var zoneExists = await dbContext.CoverageZones.AnyAsync(z => z.Id == request.ZoneId, ct);
        if (!zoneExists)
        {
            errors["zoneId"] = ["Zona selectată nu există."];
        }

        if (request.CategoryId.HasValue)
        {
            var catExists = await dbContext.Categories.AnyAsync(c => c.Id == request.CategoryId.Value, ct);
            if (!catExists)
            {
                errors["categoryId"] = ["Categoria selectată nu există."];
            }
        }

        if (errors.Count > 0)
        {
            throw new ApiException(
                StatusCodes.Status400BadRequest,
                "VALIDATION_ERROR",
                "Datele introduse nu sunt valide.",
                errors);
        }

        var duplicateExists = await dbContext.ExternalAuthorityContacts.AnyAsync(
            c => c.ZoneId == request.ZoneId &&
                 c.CategoryId == request.CategoryId &&
                 (!excludeId.HasValue || c.Id != excludeId.Value),
            ct);
        if (duplicateExists)
        {
            throw new ApiException(
                StatusCodes.Status409Conflict,
                "CONTACT_ALREADY_EXISTS",
                "Există deja un contact de email configurat pentru această combinație de zonă și categorie.");
        }

        return (institutionName, email);
    }

    private async Task<ExternalAuthorityContactDto> LoadExternalContactDtoAsync(int id, CancellationToken ct)
    {
        var loaded = await dbContext.ExternalAuthorityContacts
            .AsNoTracking()
            .Include(c => c.Zone)
            .Include(c => c.Category)
            .FirstAsync(c => c.Id == id, ct);

        return ToExternalContactDto(loaded);
    }

    private static ExternalAuthorityContactDto ToExternalContactDto(ExternalAuthorityContact c) =>
        new(
            c.Id,
            c.ZoneId,
            c.Zone?.Name ?? string.Empty,
            c.CategoryId,
            c.Category?.Name,
            c.InstitutionName,
            c.Email);

    private static ReportEmailDispatchDto ToDispatchDto(ReportEmailDispatch d) =>
        new(d.ZoneName, d.RecipientInstitution, d.RecipientEmail, d.Status, DateTime.SpecifyKind(d.SentAt, DateTimeKind.Utc));
}
