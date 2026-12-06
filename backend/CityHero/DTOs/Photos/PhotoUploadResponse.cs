namespace CityHero.DTOs.Photos;

public record PhotoUploadResponse(
    string FileName,
    string PhotoPath,
    string ContentType,
    long SizeBytes);
