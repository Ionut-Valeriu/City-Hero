using CityHero.Data.Entities;

namespace CityHero.Services;

public interface IJwtTokenService
{
    (string Token, DateTime ExpiresAt) GenerateToken(User user);
}
