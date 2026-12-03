using System.Text.Json;
using CityHero.DTOs;
using CityHero.Exceptions;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;

namespace CityHero.Middleware;

public class ExceptionHandlingMiddleware(RequestDelegate next, ILogger<ExceptionHandlingMiddleware> logger)
{
    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase
    };

    public async Task InvokeAsync(HttpContext context)
    {
        try
        {
            await next(context);
        }
        catch (ApiException ex)
        {
            await WriteErrorAsync(context, ex.StatusCode, new ApiErrorResponse(ex.Code, ex.Message, ex.Errors));
        }
        catch (DbUpdateException ex) when (ex.InnerException is SqlException sqlEx)
        {
            await HandleSqlExceptionAsync(context, sqlEx);
        }
        catch (SqlException sqlEx)
        {
            await HandleSqlExceptionAsync(context, sqlEx);
        }
        catch (Exception ex)
        {
            logger.LogError(ex, "Unhandled exception while processing {Method} {Path}",
                context.Request.Method, context.Request.Path);
            await WriteErrorAsync(
                context,
                StatusCodes.Status500InternalServerError,
                new ApiErrorResponse("INTERNAL_ERROR", "A apărut o eroare neașteptată pe server."));
        }
    }

    public static (int StatusCode, string Code, string Message) MapSqlError(int errorNumber) =>
        errorNumber switch
        {
            2627 or 2601 => (
                StatusCodes.Status409Conflict,
                "CONFLICT",
                "Înregistrarea există deja sau încalcă o regulă de unicitate."),
            547 => (
                StatusCodes.Status400BadRequest,
                "VALIDATION_ERROR",
                "Datele introduse nu respectă constrângerile bazei de date."),
            50001 => (
                StatusCodes.Status400BadRequest,
                "BUSINESS_RULE_VIOLATION",
                "Rolul unui cont nu poate fi modificat."),
            50002 => (
                StatusCodes.Status400BadRequest,
                "BUSINESS_RULE_VIOLATION",
                "Doar conturile de tip Autoritate pot aparține unei instituții."),
            50003 => (
                StatusCodes.Status400BadRequest,
                "BUSINESS_RULE_VIOLATION",
                "Sancțiunea nu poate fi aplicată pentru acest utilizator sau în această perioadă."),
            50004 => (
                StatusCodes.Status400BadRequest,
                "BUSINESS_RULE_VIOLATION",
                "Sesizările și istoricul acestora nu pot fi modificate sau șterse direct."),
            50010 => (
                StatusCodes.Status400BadRequest,
                "BUSINESS_RULE_VIOLATION",
                "Este permisă înregistrarea unei singure acțiuni pe rând."),
            50011 => (
                StatusCodes.Status403Forbidden,
                "FORBIDDEN",
                "Rolul dumneavoastră nu are permisiunea de a efectua această acțiune."),
            50012 => (
                StatusCodes.Status403Forbidden,
                "INSTITUTION_NOT_APPROVED",
                "Contul instituțional nu a fost încă aprobat de către Administrator."),
            50013 => (
                StatusCodes.Status403Forbidden,
                "ACCOUNT_BLOCKED",
                "Contul dumneavoastră este blocat."),
            50014 => (
                StatusCodes.Status404NotFound,
                "NOT_FOUND",
                "Sesizarea specificată nu există."),
            50015 => (
                StatusCodes.Status400BadRequest,
                "BUSINESS_RULE_VIOLATION",
                "Acțiunea nu este permisă pentru starea curentă a sesizării."),
            50016 => (
                StatusCodes.Status400BadRequest,
                "BUSINESS_RULE_VIOLATION",
                "Această tranziție de stare nu este permisă."),
            50017 => (
                StatusCodes.Status400BadRequest,
                "BUSINESS_RULE_VIOLATION",
                "Nu puteți vota propria sesizare."),
            50018 => (
                StatusCodes.Status400BadRequest,
                "BUSINESS_RULE_VIOLATION",
                "Sesizarea necesită cel puțin 3 contestări pentru această acțiune."),
            50019 => (
                StatusCodes.Status400BadRequest,
                "BUSINESS_RULE_VIOLATION",
                "Puteți trimite cel mult 5 sesizări pe zi."),
            >= 50001 and <= 50019 => (
                StatusCodes.Status400BadRequest,
                "BUSINESS_RULE_VIOLATION",
                "Operațiunea nu respectă regulile aplicației."),
            _ => (
                StatusCodes.Status500InternalServerError,
                "DATABASE_ERROR",
                "Eroare la procesarea operațiunii în baza de date.")
        };

    private async Task HandleSqlExceptionAsync(HttpContext context, SqlException sqlEx)
    {
        logger.LogWarning("SQL error {Number} on {Path}: {Message}",
            sqlEx.Number, context.Request.Path, sqlEx.Message);

        var (status, code, message) = MapSqlError(sqlEx.Number);
        await WriteErrorAsync(context, status, new ApiErrorResponse(code, message));
    }

    private static async Task WriteErrorAsync(HttpContext context, int statusCode, ApiErrorResponse body)
    {
        if (context.Response.HasStarted)
        {
            return;
        }

        context.Response.StatusCode = statusCode;
        context.Response.ContentType = "application/json; charset=utf-8";
        await context.Response.WriteAsync(JsonSerializer.Serialize(body, JsonOptions));
    }
}
