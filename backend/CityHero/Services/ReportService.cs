using System.Text.RegularExpressions;
using CityHero.Data.Views;
using CityHero.DTOs.Authority;
using CityHero.DTOs.Reports;
using CityHero.Exceptions;
using CityHero.Repositories;

namespace CityHero.Services;

public partial class ReportService(
    ICategoryRepository categoryRepository,
    IReportRepository reportRepository,
    IProfileRepository profileRepository,
    IPhotoStorageService? photoStorageService = null,
    IAuthorityRoutingService? routingService = null) : IReportService
{
    public const double AutoConfirmRadiusMeters = 10.0;
    public const double DuplicateWarningRadiusMeters = 50.0;

    private static readonly HashSet<string> OpenStatuses = new(StringComparer.OrdinalIgnoreCase)
    {
        "Registered",
        "InReview",
        "InProgress"
    };

    private static readonly Dictionary<string, string[]> AllowedTransitions = new(StringComparer.OrdinalIgnoreCase)
    {
        ["Registered"] = ["InReview"],
        ["InReview"] = ["InProgress", "Rejected", "Duplicate"],
        ["InProgress"] = ["Resolved"]
    };

    private static readonly Dictionary<string, string> CanonicalAuthorityStatuses = new(StringComparer.OrdinalIgnoreCase)
    {
        ["InReview"] = "InReview",
        ["InProgress"] = "InProgress",
        ["Resolved"] = "Resolved",
        ["Rejected"] = "Rejected",
        ["Duplicate"] = "Duplicate"
    };

    [GeneratedRegex("^/api/photos/[a-f0-9]{32}\\.(jpg|png)$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex SafePhotoPathRegex();

    public async Task<List<CategoryDto>> GetCategoriesAsync(CancellationToken ct = default)
    {
        var categories = await categoryRepository.GetAllAsync(ct);
        return categories.Select(c => new CategoryDto(c.Id, c.Name)).ToList();
    }

    public async Task<ReportSubmissionResult> CreateReportAsync(
        int userId,
        CreateReportRequest request,
        CancellationToken ct = default)
    {
        var errors = await ValidateCreateAsync(request, ct);
        if (errors.Count > 0)
        {
            throw new ApiException(
                StatusCodes.Status400BadRequest,
                "VALIDATION_ERROR",
                "Datele sesizării nu sunt valide.",
                errors);
        }

        var description = request.Description.Trim();
        var photoPath = string.IsNullOrWhiteSpace(request.PhotoPath) ? null : request.PhotoPath.Trim();

        var previousScore = await profileRepository.GetUserScoreAsync(userId, ct);
        var previousLevel = previousScore?.Level ?? 1;

        var openSameCategory = await reportRepository.GetOpenByCategoryAsync(request.CategoryId, ct);
        var nearest = openSameCategory
            .Select(r => new
            {
                Report = r,
                DistanceMeters = GeoDistanceCalculator.CalculateMeters(
                    request.Latitude,
                    request.Longitude,
                    r.Latitude,
                    r.Longitude)
            })
            .OrderBy(x => x.DistanceMeters)
            .FirstOrDefault();

        if (nearest is not null && nearest.DistanceMeters < AutoConfirmRadiusMeters)
        {
            if (nearest.Report.AuthorId == userId)
            {
                await TryDeleteOrphanPhotoAsync(photoPath, ct);
                throw new ApiException(
                    StatusCodes.Status409Conflict,
                    "DUPLICATE_OWN_REPORT",
                    "Ai raportat deja o problemă similară în aceeași locație (sub 10m).");
            }

            if (await reportRepository.HasUserVotedAsync(userId, nearest.Report.Id, ct))
            {
                await TryDeleteOrphanPhotoAsync(photoPath, ct);
                throw new ApiException(
                    StatusCodes.Status409Conflict,
                    "ALREADY_CONFIRMED",
                    "Ai confirmat deja această sesizare aflată la mai puțin de 10m.");
            }

            await reportRepository.AddVoteActionAsync(userId, nearest.Report.Id, "Confirm", ct);
            await TryDeleteOrphanPhotoAsync(photoPath, ct);

            var updatedReport = await reportRepository.GetByIdAsync(nearest.Report.Id, ct) ?? nearest.Report;
            var newScore = await profileRepository.GetUserScoreAsync(userId, ct);
            var currentXp = newScore?.Xp ?? 0;
            var currentLevel = newScore?.Level ?? 1;

            return new ReportSubmissionResult(
                StatusCodes.Status200OK,
                SuccessBody: new CreateReportResponse(
                    Outcome: "AutoConfirmed",
                    Message: "Există deja o sesizare similară la mai puțin de 10m. Aceasta a fost confirmată automat!",
                    Report: ToDto(updatedReport),
                    CurrentXp: currentXp,
                    CurrentLevel: currentLevel,
                    LeveledUp: currentLevel > previousLevel));
        }

        if (nearest is not null &&
            nearest.DistanceMeters <= DuplicateWarningRadiusMeters &&
            !request.ForceCreate)
        {
            // Keep uploaded photo intact here so the user can reuse it if choosing "No, it is another issue".
            var rounded = Math.Round(nearest.DistanceMeters, 1);
            return new ReportSubmissionResult(
                StatusCodes.Status409Conflict,
                DuplicateWarning: new DuplicateWarningResponse(
                    Code: "NEARBY_DUPLICATE_WARNING",
                    Message: $"Există deja o sesizare similară la {rounded:0.#} m distanță. Doriți să o confirmați?",
                    NearbyReport: new NearbyReportDto(ToDto(nearest.Report), rounded)));
        }

        ReportDetailView created;
        try
        {
            created = await reportRepository.CreateReportAsync(
                userId,
                request.CategoryId,
                description,
                request.Severity,
                request.Latitude,
                request.Longitude,
                photoPath,
                ct);
        }
        catch
        {
            await TryDeleteOrphanPhotoAsync(photoPath, ct);
            throw;
        }

        var scoreAfterCreate = await profileRepository.GetUserScoreAsync(userId, ct);
        var xpAfterCreate = scoreAfterCreate?.Xp ?? 0;
        var levelAfterCreate = scoreAfterCreate?.Level ?? 1;

        var emailDispatch = routingService is not null
            ? await routingService.DispatchFallbackEmailIfNeededAsync(created, ct)
            : null;
        var snapshot = routingService is not null
            ? (await routingService.GetRoutingSnapshotsAsync([created], ct)).GetValueOrDefault(created.Id)
            : null;

        var createdMessage = emailDispatch is not null
            ? $"Sesizarea a fost înregistrată și transmisă automat pe email către {emailDispatch.RecipientInstitution} ({emailDispatch.RecipientEmail})."
            : snapshot?.AssignedInstitutionName is not null
                ? $"Sesizarea a fost înregistrată și direcționată către {snapshot.AssignedInstitutionName}{(snapshot.ZoneName is not null ? $" ({snapshot.ZoneName})" : string.Empty)}."
                : "Sesizarea a fost înregistrată cu succes!";

        return new ReportSubmissionResult(
            StatusCodes.Status201Created,
            SuccessBody: new CreateReportResponse(
                Outcome: "Created",
                Message: createdMessage,
                Report: ToDto(created, snapshot),
                CurrentXp: xpAfterCreate,
                CurrentLevel: levelAfterCreate,
                LeveledUp: levelAfterCreate > previousLevel));
    }

    public Task<CreateReportResponse> ConfirmReportAsync(
        int userId,
        int reportId,
        CancellationToken ct = default) =>
        VoteReportAsync(userId, reportId, new VoteReportRequest("Confirm"), ct);

    public async Task<CreateReportResponse> VoteReportAsync(
        int userId,
        int reportId,
        VoteReportRequest request,
        CancellationToken ct = default)
    {
        var rawType = request?.Type?.Trim();
        var voteType = rawType?.ToLowerInvariant() switch
        {
            "confirm" => "Confirm",
            "deny" => "Deny",
            _ => null
        };

        if (voteType is null)
        {
            throw new ApiException(
                StatusCodes.Status400BadRequest,
                "VALIDATION_ERROR",
                "Tipul votului nu este valid.",
                new Dictionary<string, string[]>
                {
                    ["type"] = ["Tipul votului trebuie să fie 'Confirm' sau 'Deny'."]
                });
        }

        var report = await reportRepository.GetByIdAsync(reportId, ct)
            ?? throw new ApiException(
                StatusCodes.Status404NotFound,
                "NOT_FOUND",
                "Sesizarea nu a fost găsită.");

        if (!OpenStatuses.Contains(report.Status))
        {
            throw new ApiException(
                StatusCodes.Status400BadRequest,
                "BUSINESS_RULE_VIOLATION",
                "Doar sesizările deschise pot fi confirmate sau infirmate.");
        }

        if (report.AuthorId == userId)
        {
            throw new ApiException(
                StatusCodes.Status409Conflict,
                "SELF_VOTE_NOT_ALLOWED",
                "Nu puteți vota propria sesizare.");
        }

        if (await reportRepository.HasUserVotedAsync(userId, reportId, ct))
        {
            throw new ApiException(
                StatusCodes.Status409Conflict,
                "ALREADY_VOTED",
                "Ați votat deja această sesizare.");
        }

        var previousScore = await profileRepository.GetUserScoreAsync(userId, ct);
        var previousLevel = previousScore?.Level ?? 1;

        await reportRepository.AddVoteActionAsync(userId, reportId, voteType, ct);

        var updated = await reportRepository.GetByIdAsync(reportId, ct) ?? report;
        var newScore = await profileRepository.GetUserScoreAsync(userId, ct);
        var currentXp = newScore?.Xp ?? 0;
        var currentLevel = newScore?.Level ?? 1;

        var isConfirm = voteType == "Confirm";
        return new CreateReportResponse(
            Outcome: isConfirm ? "Confirmed" : "Denied",
            Message: isConfirm
                ? "Sesizarea a fost confirmată cu succes!"
                : "Votul de infirmare a fost înregistrat!",
            Report: ToDto(updated),
            CurrentXp: currentXp,
            CurrentLevel: currentLevel,
            LeveledUp: currentLevel > previousLevel);
    }

    public async Task<UpdateReportStatusResponse> UpdateStatusAsync(
        int authorityUserId,
        int reportId,
        UpdateReportStatusRequest request,
        CancellationToken ct = default)
    {
        var errors = new Dictionary<string, string[]>();

        var rawStatus = request?.NewStatus?.Trim() ?? string.Empty;
        if (!CanonicalAuthorityStatuses.TryGetValue(rawStatus, out var canonicalStatus))
        {
            errors["newStatus"] = ["Starea selectată nu este validă (InReview, InProgress, Resolved, Rejected, Duplicate)."];
        }

        var note = request?.Note?.Trim() ?? string.Empty;
        if (note.Length == 0 || note.Length > 500)
        {
            errors["note"] = ["Nota explicativă pentru cetățeni este obligatorie (maxim 500 de caractere)."];
        }

        if (errors.Count > 0)
        {
            throw new ApiException(
                StatusCodes.Status400BadRequest,
                "VALIDATION_ERROR",
                "Datele pentru actualizarea stării nu sunt valide.",
                errors);
        }

        var report = await reportRepository.GetByIdAsync(reportId, ct)
            ?? throw new ApiException(
                StatusCodes.Status404NotFound,
                "NOT_FOUND",
                "Sesizarea nu a fost găsită.");

        if (!AllowedTransitions.TryGetValue(report.Status, out var allowedNext) ||
            !allowedNext.Contains(canonicalStatus!, StringComparer.Ordinal))
        {
            throw new ApiException(
                StatusCodes.Status400BadRequest,
                "BUSINESS_RULE_VIOLATION",
                $"Tranziția din starea '{report.Status}' în '{canonicalStatus}' nu este permisă.");
        }

        await reportRepository.AddStatusChangeActionAsync(authorityUserId, reportId, canonicalStatus!, note, ct);

        var updatedDetails = await GetReportDetailsAsync(reportId, authorityUserId, ct);
        return new UpdateReportStatusResponse(
            Message: "Starea sesizării a fost actualizată cu succes.",
            Report: updatedDetails);
    }

    public async Task<List<ReportDto>> GetReportsAsync(ReportQueryParameters query, CancellationToken ct = default)
    {
        var reports = await reportRepository.QueryAsync(query, ct);
        if (routingService is null || reports.Count == 0)
        {
            return reports.Select(r => ToDto(r)).ToList();
        }

        var snapshots = await routingService.GetRoutingSnapshotsAsync(reports, ct);
        return reports.Select(r => ToDto(r, snapshots.GetValueOrDefault(r.Id))).ToList();
    }

    public async Task<PagedReportsDto> GetPagedReportsAsync(ReportQueryParameters query, CancellationToken ct = default)
    {
        var page = Math.Max(1, query.Page ?? 1);
        var pageSize = Math.Clamp(query.PageSize ?? 20, 1, 100);
        var pagedQuery = query with { Page = page, PageSize = pageSize };

        var totalCount = await reportRepository.CountAsync(pagedQuery, ct);
        var reports = await reportRepository.QueryAsync(pagedQuery, ct);
        var totalPages = totalCount == 0 ? 1 : (int)Math.Ceiling(totalCount / (double)pageSize);

        var snapshots = routingService is not null && reports.Count > 0
            ? await routingService.GetRoutingSnapshotsAsync(reports, ct)
            : [];

        return new PagedReportsDto(
            Items: reports.Select(r => ToDto(r, snapshots.GetValueOrDefault(r.Id))).ToList(),
            TotalCount: totalCount,
            Page: page,
            PageSize: pageSize,
            TotalPages: totalPages);
    }

    public async Task<PagedReportsDto> GetAuthorityPagedReportsAsync(
        int authorityUserId,
        ReportQueryParameters query,
        string scope = "assigned",
        CancellationToken ct = default)
    {
        if (routingService is null || string.Equals(scope, "all", StringComparison.OrdinalIgnoreCase))
        {
            return await GetPagedReportsAsync(query, ct);
        }

        var page = Math.Max(1, query.Page ?? 1);
        var pageSize = Math.Clamp(query.PageSize ?? 20, 1, 100);
        var unfilteredQuery = query with { Page = null, PageSize = null };
        var allMatching = await reportRepository.QueryAsync(unfilteredQuery, ct);
        var scoped = await routingService.FilterReportsForAuthorityAsync(authorityUserId, allMatching, ct);

        var totalCount = scoped.Count;
        var totalPages = totalCount == 0 ? 1 : (int)Math.Ceiling(totalCount / (double)pageSize);
        var pageItems = scoped.Skip((page - 1) * pageSize).Take(pageSize).ToList();
        var snapshots = pageItems.Count > 0
            ? await routingService.GetRoutingSnapshotsAsync(pageItems, ct)
            : [];

        return new PagedReportsDto(
            Items: pageItems.Select(r => ToDto(r, snapshots.GetValueOrDefault(r.Id))).ToList(),
            TotalCount: totalCount,
            Page: page,
            PageSize: pageSize,
            TotalPages: totalPages);
    }

    public async Task<ReportDto> GetReportByIdAsync(int reportId, CancellationToken ct = default)
    {
        var report = await reportRepository.GetByIdAsync(reportId, ct)
            ?? throw new ApiException(
                StatusCodes.Status404NotFound,
                "NOT_FOUND",
                "Sesizarea nu a fost găsită.");

        return ToDto(report);
    }

    public async Task<ReportDetailsDto> GetReportDetailsAsync(
        int reportId,
        int? callerUserId = null,
        CancellationToken ct = default)
    {
        var report = await reportRepository.GetByIdAsync(reportId, ct)
            ?? throw new ApiException(
                StatusCodes.Status404NotFound,
                "NOT_FOUND",
                "Sesizarea nu a fost găsită.");

        var historyRows = await reportRepository.GetHistoryAsync(reportId, ct);
        var history = historyRows.Select(ToHistoryDto).ToList();

        var latestAuthorityNote = history
            .LastOrDefault(h => h.Type == "StatusChange" && !string.IsNullOrWhiteSpace(h.Note))
            ?.Note;

        string? currentUserVote = null;
        if (callerUserId.HasValue)
        {
            currentUserVote = await reportRepository.GetUserVoteAsync(callerUserId.Value, reportId, ct);
        }

        var snapshot = routingService is not null
            ? (await routingService.GetRoutingSnapshotsAsync([report], ct)).GetValueOrDefault(report.Id)
            : null;

        return new ReportDetailsDto(
            Id: report.Id,
            CategoryId: report.CategoryId,
            CategoryName: report.CategoryName,
            Description: report.Description,
            Severity: report.Severity,
            Latitude: report.Latitude,
            Longitude: report.Longitude,
            PhotoPath: report.PhotoPath,
            CreatedAt: DateTime.SpecifyKind(report.CreatedAt, DateTimeKind.Utc),
            Status: report.Status,
            StatusDate: DateTime.SpecifyKind(report.StatusDate, DateTimeKind.Utc),
            Confirmations: report.Confirmations,
            Denials: report.Denials,
            HeatScore: report.HeatScore,
            History: history,
            LatestAuthorityNote: latestAuthorityNote,
            CurrentUserVote: currentUserVote,
            IsOwnReport: callerUserId.HasValue && report.AuthorId == callerUserId.Value,
            ZoneName: snapshot?.ZoneName,
            AssignedInstitutionName: snapshot?.AssignedInstitutionName,
            EmailDispatch: snapshot?.EmailDispatch);
    }

    public async Task<List<ReportHistoryItemDto>> GetReportHistoryAsync(int reportId, CancellationToken ct = default)
    {
        var report = await reportRepository.GetByIdAsync(reportId, ct);
        if (report is null)
        {
            throw new ApiException(
                StatusCodes.Status404NotFound,
                "NOT_FOUND",
                "Sesizarea nu a fost găsită.");
        }

        var rows = await reportRepository.GetHistoryAsync(reportId, ct);
        return rows.Select(ToHistoryDto).ToList();
    }

    private async Task TryDeleteOrphanPhotoAsync(string? photoPath, CancellationToken ct)
    {
        if (photoStorageService is null || string.IsNullOrWhiteSpace(photoPath))
        {
            return;
        }

        try
        {
            await photoStorageService.DeletePhotoAsync(photoPath, ct);
        }
        catch
        {
            // Best-effort cleanup so business responses/errors are never masked by disk I/O issues.
        }
    }

    private async Task<Dictionary<string, string[]>> ValidateCreateAsync(
        CreateReportRequest request,
        CancellationToken ct)
    {
        var errors = new Dictionary<string, string[]>();

        if (request.CategoryId <= 0 || !await categoryRepository.ExistsAsync(request.CategoryId, ct))
        {
            errors["categoryId"] = ["Categoria selectată nu există."];
        }

        var desc = request.Description?.Trim() ?? string.Empty;
        if (desc.Length < 10 || desc.Length > 500)
        {
            errors["description"] = ["Descrierea trebuie să aibă între 10 și 500 de caractere."];
        }

        if (request.Severity < 1 || request.Severity > 5)
        {
            errors["severity"] = ["Gravitatea trebuie să fie între 1 și 5."];
        }

        if (request.Latitude < -90m || request.Latitude > 90m ||
            request.Longitude < -180m || request.Longitude > 180m)
        {
            errors["location"] = ["Coordonatele geografice nu sunt valide."];
        }

        if (!string.IsNullOrWhiteSpace(request.PhotoPath))
        {
            var trimmedPhoto = request.PhotoPath.Trim();
            if (trimmedPhoto.Length > 255 || !SafePhotoPathRegex().IsMatch(trimmedPhoto))
            {
                errors["photoPath"] = ["Calea fotografiei nu este validă."];
            }
        }

        return errors;
    }

    /// Maps internal view row to strictly GDPR-anonymous public DTO.
    public static ReportDto ToDto(ReportDetailView r) => ToDto(r, null);

    public static ReportDto ToDto(ReportDetailView r, ReportRoutingSnapshot? routing) =>
        new(
            r.Id,
            r.CategoryId,
            r.CategoryName,
            r.Description,
            r.Severity,
            r.Latitude,
            r.Longitude,
            r.PhotoPath,
            DateTime.SpecifyKind(r.CreatedAt, DateTimeKind.Utc),
            r.Status,
            DateTime.SpecifyKind(r.StatusDate, DateTimeKind.Utc),
            r.Confirmations,
            r.Denials,
            r.HeatScore,
            routing?.ZoneName,
            routing?.AssignedInstitutionName,
            routing?.EmailDispatch is not null);

    public static ReportHistoryItemDto ToHistoryDto(ReportHistoryView h) =>
        new(
            h.Id,
            h.Type,
            h.Status,
            h.Note,
            DateTime.SpecifyKind(h.CreatedAt, DateTimeKind.Utc),
            h.InstitutionName);
}
