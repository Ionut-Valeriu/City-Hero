namespace CityHero.Data.Entities;

public class InstitutionMember
{
    public int UserId { get; set; }
    public int InstitutionId { get; set; }
    public DateTime? ApprovedAt { get; set; }

    public User User { get; set; } = null!;
    public Institution Institution { get; set; } = null!;
}
