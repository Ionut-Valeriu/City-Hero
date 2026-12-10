namespace CityHero.Data.Views;

/// Read-only projection mapped to the SQL Server view vUserScores.
public class UserScoreView
{
    public int UserId { get; set; }
    public int CreatedReports { get; set; }
    public int Votes { get; set; }
    public int ResolvedReports { get; set; }
    public int Xp { get; set; }
    public int Level { get; set; }
}
