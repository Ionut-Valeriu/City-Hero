namespace CityHero.Data.Entities;

public class InstitutionCategory
{
    public int InstitutionId { get; set; }
    public int CategoryId { get; set; }

    public Institution Institution { get; set; } = null!;
    public Category Category { get; set; } = null!;
}
