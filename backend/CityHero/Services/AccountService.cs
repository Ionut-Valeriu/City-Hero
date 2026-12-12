using CityHero.DTOs.Account;
using CityHero.DTOs.Auth;
using CityHero.Exceptions;
using CityHero.Repositories;

namespace CityHero.Services;

public class AccountService(
    IUserRepository userRepository,
    IPasswordService passwordService) : IAccountService
{
    public async Task<UserSummaryDto> UpdateProfileAsync(
        int userId,
        UpdateAccountProfileRequest request,
        CancellationToken ct = default)
    {
        var fullName = request.FullName?.Trim() ?? string.Empty;
        if (fullName.Length < 2 || fullName.Length > 100)
        {
            throw new ApiException(
                StatusCodes.Status400BadRequest,
                "VALIDATION_ERROR",
                "Datele introduse nu sunt valide.",
                new Dictionary<string, string[]>
                {
                    ["fullName"] = ["Numele complet trebuie să aibă între 2 și 100 de caractere."]
                });
        }

        var user = await userRepository.GetByIdWithInstitutionAsync(userId, ct)
            ?? throw new ApiException(
                StatusCodes.Status404NotFound,
                "NOT_FOUND",
                "Utilizatorul nu a fost găsit.");

        user.FullName = fullName;
        await userRepository.SaveChangesAsync(ct);

        return new UserSummaryDto(
            user.Id,
            user.RoleCode,
            user.FullName,
            user.Email,
            user.InstitutionMember?.Institution?.Name);
    }

    public async Task ChangePasswordAsync(
        int userId,
        ChangePasswordRequest request,
        CancellationToken ct = default)
    {
        var errors = new Dictionary<string, string[]>();
        var currentPassword = request.CurrentPassword ?? string.Empty;
        var newPassword = request.NewPassword ?? string.Empty;

        if (string.IsNullOrEmpty(currentPassword))
        {
            errors["currentPassword"] = ["Introduceți parola curentă."];
        }

        if (newPassword.Length < 8)
        {
            errors["newPassword"] = ["Parola nouă trebuie să aibă cel puțin 8 caractere."];
        }

        if (errors.Count > 0)
        {
            throw new ApiException(
                StatusCodes.Status400BadRequest,
                "VALIDATION_ERROR",
                "Datele introduse nu sunt valide.",
                errors);
        }

        var user = await userRepository.GetByIdWithInstitutionAsync(userId, ct)
            ?? throw new ApiException(
                StatusCodes.Status404NotFound,
                "NOT_FOUND",
                "Utilizatorul nu a fost găsit.");

        if (!passwordService.VerifyPassword(user, user.PasswordHash, currentPassword))
        {
            throw new ApiException(
                StatusCodes.Status400BadRequest,
                "INVALID_CURRENT_PASSWORD",
                "Parola curentă este incorectă.");
        }

        if (string.Equals(currentPassword, newPassword, StringComparison.Ordinal))
        {
            throw new ApiException(
                StatusCodes.Status400BadRequest,
                "VALIDATION_ERROR",
                "Parola nouă trebuie să fie diferită de parola curentă.");
        }

        user.PasswordHash = passwordService.HashPassword(user, newPassword);
        await userRepository.SaveChangesAsync(ct);
    }
}
