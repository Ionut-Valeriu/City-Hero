namespace CityHero.Data.Entities;

public class CoverageZone
{
    public int Id { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string City { get; set; } = string.Empty;
    public bool IsCityWide { get; set; }
    public string PolygonJson { get; set; } = "[]";

    public ICollection<InstitutionZone> InstitutionZones { get; set; } = [];
    public ICollection<ExternalAuthorityContact> ExternalContacts { get; set; } = [];
}
