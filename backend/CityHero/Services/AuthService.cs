using System.Text.RegularExpressions;
using CityHero.Data.Entities;
using CityHero.DTOs.Auth;
using CityHero.Exceptions;
using CityHero.Repositories;

namespace CityHero.Services;

public partial class AuthService(
    IUserRepository userRepository,
    IPasswordService passwordService,
    IJwtTokenService jwtTokenService,
    IAuthorityRoutingService? routingService = null) : IAuthService
{
    public async Task<AuthResponse> RegisterAsync(RegisterRequest request, CancellationToken ct = default)
    {
        var errors = ValidateRegister(request, out var normalizedRole);
        if (errors.Count > 0)
        {
            throw new ApiException(
                StatusCodes.Status400BadRequest,
                "VALIDATION_ERROR",
                "Datele introduse nu sunt valide.",
                errors);
        }

        var normalizedEmail = request.Email.Trim().ToLowerInvariant();
        var fullName = request.FullName.Trim();

        if (await userRepository.EmailExistsAsync(normalizedEmail, ct))
        {
            throw new ApiException(
                StatusCodes.Status409Conflict,
                "EMAIL_ALREADY_EXISTS",
                "Există deja un cont înregistrat cu această adresă de email.");
        }

        var tempUser = new User { Email = normalizedEmail, FullName = fullName, RoleCode = normalizedRole };
        var passwordHash = passwordService.HashPassword(tempUser, request.Password);

        if (normalizedRole == "Citizen")
        {
            var citizen = new User
            {
                RoleCode = "Citizen",
                FullName = fullName,
                Email = normalizedEmail,
                PasswordHash = passwordHash
            };

            var created = await userRepository.CreateCitizenAsync(citizen, ct);
            var (token, expiresAt) = jwtTokenService.GenerateToken(created);

            return new AuthResponse(
                PendingApproval: false,
                Token: token,
                ExpiresAt: expiresAt,
                User: ToSummary(created));
        }

        var authority = await userRepository.RegisterAuthorityAsync(
            fullName,
            normalizedEmail,
            passwordHash,
            request.InstitutionName!.Trim(),
            request.FiscalCode!.Trim(),
            ct);

        if (routingService is not null &&
            authority.InstitutionMember?.InstitutionId is int institutionId &&
            (request.RequestedZoneIds is { Count: > 0 } || request.RequestedCategoryIds is { Count: > 0 }))
        {
            await routingService.SetInitialRequestedCoverageAsync(
                institutionId,
                request.RequestedZoneIds,
                request.RequestedCategoryIds,
                ct);
        }

        return new AuthResponse(
            PendingApproval: true,
            Token: null,
            ExpiresAt: null,
            User: ToSummary(authority));
    }

    public async Task<AuthResponse> LoginAsync(LoginRequest request, CancellationToken ct = default)
    {
        var errors = new Dictionary<string, string[]>();
        var email = request.Email?.Trim().ToLowerInvariant() ?? string.Empty;
        var password = request.Password ?? string.Empty;

        if (string.IsNullOrWhiteSpace(email) || !EmailRegex().IsMatch(email))
        {
            errors["email"] = ["Introduceți o adresă de email validă."];
        }

        if (string.IsNullOrEmpty(password))
        {
            errors["password"] = ["Introduceți parola."];
        }

        if (errors.Count > 0)
        {
            throw new ApiException(
                StatusCodes.Status400BadRequest,
                "VALIDATION_ERROR",
                "Datele introduse nu sunt valide.",
                errors);
        }

        var user = await userRepository.GetByEmailWithInstitutionAsync(email, ct);
        if (user is null || !passwordService.VerifyPassword(user, user.PasswordHash, password))
        {
            throw new ApiException(
                StatusCodes.Status401Unauthorized,
                "INVALID_CREDENTIALS",
                "Email sau parolă incorectă.");
        }

        if (user.RoleCode == "Authority" && user.InstitutionMember?.ApprovedAt is null)
        {
            throw new ApiException(
                StatusCodes.Status403Forbidden,
                "INSTITUTION_NOT_APPROVED",
                "Contul instituțional nu a fost încă aprobat de către Administrator.");
        }

        var (token, expiresAt) = jwtTokenService.GenerateToken(user);
        return new AuthResponse(
            PendingApproval: false,
            Token: token,
            ExpiresAt: expiresAt,
            User: ToSummary(user));
    }

    public async Task<UserSummaryDto> GetCurrentUserAsync(int userId, CancellationToken ct = default)
    {
        var user = await userRepository.GetByIdWithInstitutionAsync(userId, ct)
            ?? throw new ApiException(StatusCodes.Status404NotFound, "NOT_FOUND", "Utilizatorul nu a fost găsit.");

        return ToSummary(user);
    }

    private static Dictionary<string, string[]> ValidateRegister(RegisterRequest request, out string normalizedRole)
    {
        var errors = new Dictionary<string, string[]>();
        normalizedRole = string.Empty;

        var accountType = request.AccountType?.Trim() ?? string.Empty;
        if (accountType.Equals("Citizen", StringComparison.OrdinalIgnoreCase))
        {
            normalizedRole = "Citizen";
        }
        else if (accountType.Equals("Authority", StringComparison.OrdinalIgnoreCase))
        {
            normalizedRole = "Authority";
        }
        else
        {
            errors["accountType"] = ["Tipul contului trebuie să fie Citizen sau Authority."];
        }

        var fullName = request.FullName?.Trim() ?? string.Empty;
        if (string.IsNullOrWhiteSpace(fullName) || fullName.Length > 100)
        {
            errors["fullName"] = ["Numele complet este obligatoriu (maxim 100 de caractere)."];
        }

        var email = request.Email?.Trim() ?? string.Empty;
        if (string.IsNullOrWhiteSpace(email) || email.Length > 100 || !EmailRegex().IsMatch(email))
        {
            errors["email"] = ["Introduceți o adresă de email validă."];
        }

        if (string.IsNullOrEmpty(request.Password) || request.Password.Length < 8)
        {
            errors["password"] = ["Parola trebuie să aibă cel puțin 8 caractere."];
        }

        if (normalizedRole == "Authority")
        {
            var instName = request.InstitutionName?.Trim() ?? string.Empty;
            if (string.IsNullOrWhiteSpace(instName) || instName.Length > 150)
            {
                errors["institutionName"] = ["Numele instituției este obligatoriu (maxim 150 de caractere)."];
            }

            var cif = request.FiscalCode?.Trim() ?? string.Empty;
            if (!FiscalCodeRegex().IsMatch(cif))
            {
                errors["fiscalCode"] = ["CIF-ul trebuie să conțină doar cifre (2–10 caractere)."];
            }
        }

        return errors;
    }

    private static UserSummaryDto ToSummary(User user) =>
        new(
            user.Id,
            user.RoleCode,
            user.FullName,
            user.Email,
            user.InstitutionMember?.Institution?.Name);

    [GeneratedRegex(@"^[^@\s]+@[^@\s]+\.[^@\s]+$", RegexOptions.Compiled)]
    private static partial Regex EmailRegex();

    [GeneratedRegex(@"^[0-9]{2,10}$", RegexOptions.Compiled)]
    private static partial Regex FiscalCodeRegex();
}
