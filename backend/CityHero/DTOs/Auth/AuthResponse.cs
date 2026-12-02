namespace CityHero.DTOs.Auth;

public record AuthResponse(
    bool PendingApproval,
    string? Token,
    DateTime? ExpiresAt,
    UserSummaryDto User);
