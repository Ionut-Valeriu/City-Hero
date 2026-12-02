namespace CityHero.Data.Entities;

public class Role
{
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;

    public ICollection<User> Users { get; set; } = [];
}
