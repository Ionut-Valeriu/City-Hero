namespace CityHero.Data.Entities;

public class InstitutionZone
{
    public int InstitutionId { get; set; }
    public int ZoneId { get; set; }

    public Institution Institution { get; set; } = null!;
    public CoverageZone Zone { get; set; } = null!;
}
