using CityHero.DTOs.Reports;

namespace CityHero.DTOs.Profile;

public record CitizenProfileDto(
    int UserId,
    string FullName,
    string Email,
    int Xp,
    int Level,
    int NextLevelXp,
    int CreatedReportsCount,
    int VotesCount,
    int ResolvedReportsCount,
    List<ReportDto> MyReports);
