namespace CityHero.Data.Entities;

public class User
{
    public int Id { get; set; }
    public string RoleCode { get; set; } = string.Empty;
    public string FullName { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string PasswordHash { get; set; } = string.Empty;
    public DateTime CreatedAt { get; set; }

    public Role Role { get; set; } = null!;
    public InstitutionMember? InstitutionMember { get; set; }
    public ICollection<Sanction> Sanctions { get; set; } = [];
    public ICollection<ReportAction> Actions { get; set; } = [];
}
