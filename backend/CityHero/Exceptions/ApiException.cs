namespace CityHero.Exceptions;

public class ApiException(
    int statusCode,
    string code,
    string message,
    Dictionary<string, string[]>? errors = null) : Exception(message)
{
    public int StatusCode { get; } = statusCode;
    public string Code { get; } = code;
    public Dictionary<string, string[]>? Errors { get; } = errors;
}
