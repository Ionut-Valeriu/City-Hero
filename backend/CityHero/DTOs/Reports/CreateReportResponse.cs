namespace CityHero.DTOs.Reports;

public record CreateReportResponse(
    string Outcome,
    string Message,
    ReportDto Report,
    int CurrentXp,
    int CurrentLevel,
    bool LeveledUp);
