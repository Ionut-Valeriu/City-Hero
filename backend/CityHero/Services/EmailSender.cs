using System.Net;
using System.Net.Mail;
using CityHero.Options;
using Microsoft.Extensions.Options;

namespace CityHero.Services;

public record EmailSendResult(string Status, string? ErrorMessage = null);

public interface IEmailSender
{
    Task<EmailSendResult> SendAsync(
        string toEmail,
        string subject,
        string htmlBody,
        CancellationToken ct = default);
}

public class SmtpEmailSender(
    IOptions<SmtpOptions> options,
    ILogger<SmtpEmailSender> logger) : IEmailSender
{
    public async Task<EmailSendResult> SendAsync(
        string toEmail,
        string subject,
        string htmlBody,
        CancellationToken ct = default)
    {
        var cfg = options.Value;
        if (string.IsNullOrWhiteSpace(cfg.Host))
        {
            logger.LogInformation(
                "SMTP_HOST is not configured; recording fallback dispatch to {Recipient} ({Subject}) without network send.",
                toEmail, subject);
            return new EmailSendResult("Logged");
        }

        try
        {
            using var message = new MailMessage
            {
                From = new MailAddress(cfg.FromAddress, cfg.FromName),
                Subject = subject,
                Body = htmlBody,
                IsBodyHtml = true
            };
            message.To.Add(new MailAddress(toEmail));

            using var client = new SmtpClient(cfg.Host, cfg.Port)
            {
                EnableSsl = cfg.UseSsl,
                DeliveryMethod = SmtpDeliveryMethod.Network,
                Timeout = 10_000
            };

            if (!string.IsNullOrWhiteSpace(cfg.Username))
            {
                client.Credentials = new NetworkCredential(cfg.Username, cfg.Password ?? string.Empty);
            }

            await client.SendMailAsync(message, ct);
            logger.LogInformation("Sent fallback authority notification email to {Recipient} via {Host}:{Port}.", toEmail, cfg.Host, cfg.Port);
            return new EmailSendResult("Sent");
        }
        catch (Exception ex)
        {
            logger.LogWarning(ex, "Failed to send fallback authority notification email to {Recipient}.", toEmail);
            return new EmailSendResult("Failed", ex.Message.Length > 280 ? ex.Message[..280] : ex.Message);
        }
    }
}
