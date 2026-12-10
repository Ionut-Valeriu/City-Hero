using System.Text.RegularExpressions;
using CityHero.Data.Views;
using CityHero.DTOs.Reports;
using CityHero.Exceptions;
using CityHero.Repositories;

namespace CityHero.Services;

public partial class ReportService(
    ICategoryRepository categoryRepository,
    IReportRepository reportRepository,
    IProfileRepository profileRepository) : IReportService
{
    public const double AutoConfirmRadiusMeters = 10.0;
    public const double DuplicateWarningRadiusMeters = 50.0;

    private static readonly HashSet<string> OpenStatuses = new(StringComparer.OrdinalIgnoreCase)
    {
        "Registered",
        "InReview",
        "InProgress"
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
                throw new ApiException(
                    StatusCodes.Status409Conflict,
                    "DUPLICATE_OWN_REPORT",
                    "Ai raportat deja o problemă similară în aceeași locație (sub 10m).");
            }

            if (await reportRepository.HasUserVotedAsync(userId, nearest.Report.Id, ct))
            {
                throw new ApiException(
                    StatusCodes.Status409Conflict,
                    "ALREADY_CONFIRMED",
                    "Ai confirmat deja această sesizare aflată la mai puțin de 10m.");
            }

            await reportRepository.AddConfirmActionAsync(userId, nearest.Report.Id, ct);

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
            var rounded = Math.Round(nearest.DistanceMeters, 1);
            return new ReportSubmissionResult(
                StatusCodes.Status409Conflict,
                DuplicateWarning: new DuplicateWarningResponse(
                    Code: "NEARBY_DUPLICATE_WARNING",
                    Message: $"Există deja o sesizare similară la {rounded:0.#} m distanță. Doriți să o confirmați?",
                    NearbyReport: new NearbyReportDto(ToDto(nearest.Report), rounded)));
        }

        var created = await reportRepository.CreateReportAsync(
            userId,
            request.CategoryId,
            description,
            request.Severity,
            request.Latitude,
            request.Longitude,
            photoPath,
            ct);

        var scoreAfterCreate = await profileRepository.GetUserScoreAsync(userId, ct);
        var xpAfterCreate = scoreAfterCreate?.Xp ?? 0;
        var levelAfterCreate = scoreAfterCreate?.Level ?? 1;

        return new ReportSubmissionResult(
            StatusCodes.Status201Created,
            SuccessBody: new CreateReportResponse(
                Outcome: "Created",
                Message: "Sesizarea a fost înregistrată cu succes!",
                Report: ToDto(created),
                CurrentXp: xpAfterCreate,
                CurrentLevel: levelAfterCreate,
                LeveledUp: levelAfterCreate > previousLevel));
    }

    public async Task<CreateReportResponse> ConfirmReportAsync(
        int userId,
        int reportId,
        CancellationToken ct = default)
    {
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
                "Doar sesizările deschise pot fi confirmate.");
        }

        if (report.AuthorId == userId)
        {
            throw new ApiException(
                StatusCodes.Status400BadRequest,
                "BUSINESS_RULE_VIOLATION",
                "Nu puteți confirma propria sesizare.");
        }

        if (await reportRepository.HasUserVotedAsync(userId, reportId, ct))
        {
            throw new ApiException(
                StatusCodes.Status409Conflict,
                "ALREADY_CONFIRMED",
                "Ați votat deja această sesizare.");
        }

        var previousScore = await profileRepository.GetUserScoreAsync(userId, ct);
        var previousLevel = previousScore?.Level ?? 1;

        await reportRepository.AddConfirmActionAsync(userId, reportId, ct);

        var updated = await reportRepository.GetByIdAsync(reportId, ct) ?? report;
        var newScore = await profileRepository.GetUserScoreAsync(userId, ct);
        var currentXp = newScore?.Xp ?? 0;
        var currentLevel = newScore?.Level ?? 1;

        return new CreateReportResponse(
            Outcome: "Confirmed",
            Message: "Sesizarea a fost confirmată cu succes!",
            Report: ToDto(updated),
            CurrentXp: currentXp,
            CurrentLevel: currentLevel,
            LeveledUp: currentLevel > previousLevel);
    }

    public async Task<List<ReportDto>> GetReportsAsync(ReportQueryParameters query, CancellationToken ct = default)
    {
        var reports = await reportRepository.QueryAsync(query, ct);
        return reports.Select(ToDto).ToList();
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
    public static ReportDto ToDto(ReportDetailView r) =>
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
            r.HeatScore);
}
