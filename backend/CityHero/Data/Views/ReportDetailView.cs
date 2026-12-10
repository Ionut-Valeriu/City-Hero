namespace CityHero.Data.Views;

/// Read-only projection mapped to the SQL Server view vReportDetails.
public class ReportDetailView
{
    public int Id { get; set; }
    public int CategoryId { get; set; }
    public string CategoryName { get; set; } = string.Empty;
    public string Description { get; set; } = string.Empty;
    public byte Severity { get; set; }
    public decimal Latitude { get; set; }
    public decimal Longitude { get; set; }
    public string? PhotoPath { get; set; }
    public int AuthorId { get; set; }
    public DateTime CreatedAt { get; set; }
    public string Status { get; set; } = string.Empty;
    public DateTime StatusDate { get; set; }
    public int Confirmations { get; set; }
    public int Denials { get; set; }
    public int HeatScore { get; set; }
}
