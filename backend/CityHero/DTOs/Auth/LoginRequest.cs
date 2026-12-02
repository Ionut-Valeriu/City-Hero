namespace CityHero.DTOs.Auth;

public record LoginRequest(
    string Email,
    string Password);
