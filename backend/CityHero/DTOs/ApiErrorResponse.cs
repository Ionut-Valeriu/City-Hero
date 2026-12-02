namespace CityHero.DTOs;

public record ApiErrorResponse(
    string Code,
    string Message,
    Dictionary<string, string[]>? Errors = null);
