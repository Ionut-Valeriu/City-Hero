namespace CityHero.Data.Entities;

public class Category
{
    public int Id { get; set; }
    public string Name { get; set; } = string.Empty;

    public ICollection<Report> Reports { get; set; } = [];
    public ICollection<InstitutionCategory> InstitutionCategories { get; set; } = [];
}
