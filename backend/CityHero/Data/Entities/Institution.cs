namespace CityHero.Data.Entities;

public class Institution
{
    public int Id { get; set; }
    public string Name { get; set; } = string.Empty;
    public string FiscalCode { get; set; } = string.Empty;

    public ICollection<InstitutionMember> Members { get; set; } = [];
}
