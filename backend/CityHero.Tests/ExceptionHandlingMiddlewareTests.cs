using CityHero.Middleware;
using Microsoft.AspNetCore.Http;

namespace CityHero.Tests;

public class ExceptionHandlingMiddlewareTests
{
    [Theory]
    [InlineData(2627, StatusCodes.Status409Conflict, "CONFLICT")]
    [InlineData(2601, StatusCodes.Status409Conflict, "CONFLICT")]
    [InlineData(547, StatusCodes.Status400BadRequest, "VALIDATION_ERROR")]
    [InlineData(50001, StatusCodes.Status400BadRequest, "BUSINESS_RULE_VIOLATION")]
    [InlineData(50002, StatusCodes.Status400BadRequest, "BUSINESS_RULE_VIOLATION")]
    [InlineData(50003, StatusCodes.Status400BadRequest, "BUSINESS_RULE_VIOLATION")]
    [InlineData(50004, StatusCodes.Status400BadRequest, "BUSINESS_RULE_VIOLATION")]
    [InlineData(50010, StatusCodes.Status400BadRequest, "BUSINESS_RULE_VIOLATION")]
    [InlineData(50011, StatusCodes.Status403Forbidden, "FORBIDDEN")]
    [InlineData(50012, StatusCodes.Status403Forbidden, "INSTITUTION_NOT_APPROVED")]
    [InlineData(50013, StatusCodes.Status403Forbidden, "ACCOUNT_BLOCKED")]
    [InlineData(50014, StatusCodes.Status404NotFound, "NOT_FOUND")]
    [InlineData(50015, StatusCodes.Status400BadRequest, "BUSINESS_RULE_VIOLATION")]
    [InlineData(50016, StatusCodes.Status400BadRequest, "BUSINESS_RULE_VIOLATION")]
    [InlineData(50017, StatusCodes.Status400BadRequest, "BUSINESS_RULE_VIOLATION")]
    [InlineData(50018, StatusCodes.Status400BadRequest, "BUSINESS_RULE_VIOLATION")]
    [InlineData(50019, StatusCodes.Status400BadRequest, "BUSINESS_RULE_VIOLATION")]
    [InlineData(99999, StatusCodes.Status500InternalServerError, "DATABASE_ERROR")]
    public void MapSqlError_ReturnsExpectedStatusCodeAndRomanianMessage(
        int sqlErrorNumber,
        int expectedStatus,
        string expectedCode)
    {
        var (status, code, message) = ExceptionHandlingMiddleware.MapSqlError(sqlErrorNumber);

        Assert.Equal(expectedStatus, status);
        Assert.Equal(expectedCode, code);
        Assert.False(string.IsNullOrWhiteSpace(message));
        // Ensure raw English SQL trigger messages never leak to clients
        Assert.DoesNotContain("cannot", message, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("allowed", message, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("approved", message, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("blocked", message, StringComparison.OrdinalIgnoreCase);
    }
}
