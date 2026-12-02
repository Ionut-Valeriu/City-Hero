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

    private async Task HandleSqlExceptionAsync(HttpContext context, SqlException sqlEx)
    {
        logger.LogWarning("SQL error {Number} on {Path}: {Message}",
            sqlEx.Number, context.Request.Path, sqlEx.Message);

        var (status, code, message) = sqlEx.Number switch
        {
            2627 or 2601 => (
                StatusCodes.Status409Conflict,
                "CONFLICT",
                "Înregistrarea există deja sau încalcă o regulă de unicitate."),
            547 => (
                StatusCodes.Status400BadRequest,
                "VALIDATION_ERROR",
                "Datele introduse nu respectă constrângerile bazei de date."),
            50011 or 50012 or 50013 => (
                StatusCodes.Status403Forbidden,
                "FORBIDDEN",
                sqlEx.Message),
            >= 50001 and <= 50019 => (
                StatusCodes.Status400BadRequest,
                "BUSINESS_RULE_VIOLATION",
                sqlEx.Message),
            _ => (
                StatusCodes.Status500InternalServerError,
                "DATABASE_ERROR",
                "Eroare la procesarea operațiunii în baza de date.")
        };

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
