namespace CityHero.Data.Entities;

public class Report
{
    public int Id { get; set; }
    public int CategoryId { get; set; }
    public string Description { get; set; } = string.Empty;
    public byte Severity { get; set; }
    public decimal Latitude { get; set; }
    public decimal Longitude { get; set; }
    public string? PhotoPath { get; set; }

    public Category Category { get; set; } = null!;
    public ICollection<ReportAction> Actions { get; set; } = [];
}
