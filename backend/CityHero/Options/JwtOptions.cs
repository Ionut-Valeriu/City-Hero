namespace CityHero.Options;

public class JwtOptions
{
    public const string SectionName = "Jwt";

    public string Issuer { get; set; } = "CityHero";
    public string Audience { get; set; } = "CityHeroClient";
    public string Key { get; set; } = string.Empty;
    public int ExpirationMinutes { get; set; } = 1440;
}
