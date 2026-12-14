namespace CityHero.Options;

public class SmtpOptions
{
    public const string SectionName = "Smtp";

    public string? Host { get; set; }
    public int Port { get; set; } = 1025;
    public string FromAddress { get; set; } = "noreply@cityhero.ro";
    public string FromName { get; set; } = "CityHero";
    public string? Username { get; set; }
    public string? Password { get; set; }
    public bool UseSsl { get; set; } = false;
}
