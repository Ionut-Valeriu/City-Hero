namespace CityHero.Data.Views;

public class ReportHistoryView
{
    public long Id { get; set; }
    public int ReportId { get; set; }
    public string Type { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public string? Note { get; set; }
    public DateTime CreatedAt { get; set; }
    public string? InstitutionName { get; set; }
}
