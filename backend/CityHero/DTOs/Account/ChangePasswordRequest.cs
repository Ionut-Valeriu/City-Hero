namespace CityHero.DTOs.Account;

public record ChangePasswordRequest(string CurrentPassword, string NewPassword);
