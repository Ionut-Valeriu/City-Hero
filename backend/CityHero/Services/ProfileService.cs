using CityHero.DTOs.Profile;
using CityHero.Exceptions;
using CityHero.Repositories;

namespace CityHero.Services;

public class ProfileService(
    IUserRepository userRepository,
    IProfileRepository profileRepository,
    IReportRepository reportRepository) : IProfileService
{
    public async Task<CitizenProfileDto> GetCitizenProfileAsync(int userId, CancellationToken ct = default)
    {
        var user = await userRepository.GetByIdWithInstitutionAsync(userId, ct)
            ?? throw new ApiException(
                StatusCodes.Status404NotFound,
                "NOT_FOUND",
                "Utilizatorul nu a fost găsit.");

        var score = await profileRepository.GetUserScoreAsync(userId, ct);
        var myReports = await reportRepository.GetByAuthorAsync(userId, ct);

        var xp = score?.Xp ?? 0;
        var level = score?.Level ?? 1;
        var nextLevelXp = level * 100;

        return new CitizenProfileDto(
            UserId: user.Id,
            FullName: user.FullName,
            Email: user.Email,
            Xp: xp,
            Level: level,
            NextLevelXp: nextLevelXp,
            CreatedReportsCount: score?.CreatedReports ?? 0,
            VotesCount: score?.Votes ?? 0,
            ResolvedReportsCount: score?.ResolvedReports ?? 0,
            MyReports: myReports.Select(ReportService.ToDto).ToList());
    }
}
