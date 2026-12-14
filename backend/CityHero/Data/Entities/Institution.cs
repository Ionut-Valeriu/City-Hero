namespace CityHero.Data.Entities;

public class Institution
{
    public int Id { get; set; }
    public string Name { get; set; } = string.Empty;
    public string FiscalCode { get; set; } = string.Empty;

    public ICollection<InstitutionMember> Members { get; set; } = [];
    public ICollection<InstitutionZone> InstitutionZones { get; set; } = [];
    public ICollection<InstitutionCategory> InstitutionCategories { get; set; } = [];
}
