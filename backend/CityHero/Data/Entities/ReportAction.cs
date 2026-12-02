namespace CityHero.Data.Entities;

public class ReportAction
{
    public long Id { get; set; }
    public int UserId { get; set; }
    public int ReportId { get; set; }
    public string Type { get; set; } = string.Empty;
    public string? NewStatus { get; set; }
    public string? Note { get; set; }
    public DateTime CreatedAt { get; set; }

    public User User { get; set; } = null!;
    public Report Report { get; set; } = null!;
}
