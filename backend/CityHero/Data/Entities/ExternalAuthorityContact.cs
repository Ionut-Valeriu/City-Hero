namespace CityHero.Data.Entities;

public class ExternalAuthorityContact
{
    public int Id { get; set; }
    public int ZoneId { get; set; }
    public int? CategoryId { get; set; }
    public string InstitutionName { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;

    public CoverageZone Zone { get; set; } = null!;
    public Category? Category { get; set; }
}
