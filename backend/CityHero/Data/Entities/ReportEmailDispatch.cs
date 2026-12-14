namespace CityHero.Data.Entities;

public class ReportEmailDispatch
{
    public int Id { get; set; }
    public int ReportId { get; set; }
    public string ZoneName { get; set; } = string.Empty;
    public string RecipientInstitution { get; set; } = string.Empty;
    public string RecipientEmail { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public DateTime SentAt { get; set; }
    public string? ErrorMessage { get; set; }

    public Report Report { get; set; } = null!;
}
