namespace CityHero.Data.Entities;

public class Sanction
{
    public int Id { get; set; }
    public int UserId { get; set; }
    public string Reason { get; set; } = string.Empty;
    public DateTime StartsAt { get; set; }
    public DateTime? EndsAt { get; set; }

    public User User { get; set; } = null!;
}
