using CityHero.Data.Entities;
using CityHero.Repositories;
using CityHero.Services;
using Microsoft.EntityFrameworkCore;

namespace CityHero.Data;

public record Epic1SeedResult(
    bool Seeded,
    string Message,
    int UsersCreated,
    int ReportsCreated,
    int ActionsCreated);

public static class Epic1DemoSeeder
{
    public const string AdminEmail = "admin@cityhero.ro";
    public const string ApprovedAuthorityEmail = "autoritate@pmb.ro";
    public const string PendingInvalidAuthorityEmail = "test.nevalid@firma-fictiva.ro";
    public const string DemoCitizen1Email = "citizen@cityhero.ro";
    public const string DemoCitizen2Email = "citizen2@cityhero.ro";
    public const string DemoCitizen3Email = "maria.stan@cityhero.ro";
    public const string DemoCitizen4Email = "dan.popescu@cityhero.ro";
    public const string DemoCitizen5Email = "elena.vasilescu@cityhero.ro";

    public const string Scenario2UnconfirmedReportDescription =
        "Panou publicitar căzut pe trotuar pe Bulevardul Decebal nr. 14 — semnalare neconfirmată în teren.";

    private sealed record DemoReportFixture(
        string AuthorEmail,
        string CategoryName,
        string Description,
        byte Severity,
        decimal Latitude,
        decimal Longitude,
        string[] VoterEmails,
        (string Status, string Note)[] Transitions);

    private static readonly DemoReportFixture[] ReportFixtures =
    [
        // Open in-progress report by Citizen A (Heat Score 35, strictly < 50)
        new(
            DemoCitizen2Email,
            "Străzi / Alei / Trotuare / Poduri",
            "Dale de pavaj desprinse pe trotuarul din dreptul stației de metrou Piața Romană.",
            3,
            44.445400m,
            26.097400m,
            [DemoCitizen3Email],
            [
                ("InReview", "Echipa de inspecție a confirmat necesitatea refacerii pavajului."),
                ("InProgress", "Zona a fost delimitată și se înlocuiesc dalele deteriorate.")
            ]),

        // Scenario 2 target report R2: open, 0 votes, Heat Score 30 (ready for 2 Denials + Authority Rejection)
        new(
            DemoCitizen5Email,
            "Pericol temporar",
            Scenario2UnconfirmedReportDescription,
            3,
            44.426200m,
            26.131800m,
            [],
            []),

        // 2 Resolved reports by Citizen A (citizen2: 3 created + 2 resolved = 70 XP before 9 votes -> 88 XP total)
        new(
            DemoCitizen2Email,
            "Salubritate",
            "Platformă de colectare selectivă blocată cu deșeuri voluminoase în cartierul Tineretului.",
            3,
            44.413900m,
            26.105800m,
            [DemoCitizen3Email],
            [
                ("InReview", "Operatorul de salubritate a fost notificat pentru ridicarea deșeurilor."),
                ("InProgress", "Echipa de salubrizare se află la locație cu autoutilitara pentru degajare."),
                ("Resolved", "Platforma a fost eliberată, igienizată și repusă în uz.")
            ]),
        new(
            DemoCitizen2Email,
            "Mobilier urban",
            "Două bănci cu șipci rupte în zona fântânilor de la Piața Unirii.",
            2,
            44.427600m,
            26.102100m,
            [DemoCitizen4Email],
            [
                ("InReview", "Solicitarea a fost introdusă în programul săptămânal de reparații mobilier urban."),
                ("InProgress", "Se înlocuiesc elementele din lemn și prinderile metalice deteriorate."),
                ("Resolved", "Băncile au fost recondiționate integral și verificate pentru siguranță.")
            ]),

        // 3 Resolved reports by Citizen B (maria.stan, leaves 2 daily slots free for Scenario 1)
        new(
            DemoCitizen3Email,
            "Iluminat public",
            "Trei stâlpi de iluminat stinși consecutiv pe Splaiul Independenței lângă Podul Izvor.",
            4,
            44.432800m,
            26.091200m,
            [DemoCitizen2Email],
            [
                ("InReview", "Defectul pe circuitul de alimentare a fost confirmat în teren."),
                ("InProgress", "Echipa de iluminat public înlocuiește corpurile LED și siguranțele arse."),
                ("Resolved", "Iluminatul public a fost complet repus în funcțiune pe tronsonul afectat.")
            ]),
        new(
            DemoCitizen3Email,
            "Spații verzi / Parcuri",
            "Creangă uscată ruptă parțial deasupra aleii principale din Parcul Herăstrău.",
            4,
            44.471200m,
            26.082700m,
            [DemoCitizen1Email, DemoCitizen2Email],
            [
                ("InReview", "Specialiștii peisagiști au evaluat arborii din zona aleii."),
                ("InProgress", "Echipa de toaletare intervine cu nacela pentru îndepărtarea crengii periculoase."),
                ("Resolved", "Creanga a fost îndepărtată în siguranță, iar aleea a fost curățată.")
            ]),
        new(
            DemoCitizen3Email,
            "Piste de biciclete",
            "Stâlpișori de delimitare rupți pe pista de biciclete de pe Calea Victoriei.",
            3,
            44.439100m,
            26.097200m,
            [DemoCitizen2Email],
            [
                ("InReview", "A fost inventariat numărul de stâlpișori reflectorizanți lipsă."),
                ("InProgress", "Echipa montează stâlpișori flexibili noi și reface marcajul rutier."),
                ("Resolved", "Delimitarea pistei de biciclete a fost refăcută complet pe întregul sector.")
            ]),

        // 3 Resolved reports by Citizen C (dan.popescu, leaves 2 daily slots free for Scenario 1)
        new(
            DemoCitizen4Email,
            "Rețele de apă / Canalizare",
            "Grătar de scurgere pluvială înfundat pe Bulevardul Aviatorilor.",
            3,
            44.462400m,
            26.086800m,
            [DemoCitizen2Email],
            [
                ("InReview", "Sesizarea a fost transmisă echipei de întreținere canalizare."),
                ("InProgress", "Autovidanja curăță gura de scurgere și conducta aferentă."),
                ("Resolved", "Scurgerea pluvială a fost decolmatată și testată cu jet de apă.")
            ]),
        new(
            DemoCitizen4Email,
            "Semnalizare rutieră",
            "Marcaj de trecere pentru pietoni șters aproape complet pe Șoseaua Kiseleff.",
            3,
            44.465900m,
            26.077100m,
            [DemoCitizen1Email, DemoCitizen2Email],
            [
                ("InReview", "Trecerea de pietoni a fost inclusă pe lista de marcaje prioritare."),
                ("InProgress", "Echipa aplică vopsea termoplastică reflectorizantă pe carosabil."),
                ("Resolved", "Marcajul pietonal a fost refăcut integral și este vizibil pe timp de noapte.")
            ]),
        new(
            DemoCitizen4Email,
            "Lucrări / Șantiere nesemnalizate",
            "Săpătură de intervenție la rețeaua termică lăsată fără balize pe Bulevardul Dacia.",
            4,
            44.446100m,
            26.106900m,
            [DemoCitizen2Email, DemoCitizen3Email],
            [
                ("InReview", "A fost notificat executantul lucrării pentru punerea în siguranță imediată."),
                ("InProgress", "S-au montat balize luminoase și s-a trecut la asfaltarea carosabilului."),
                ("Resolved", "Lucrarea a fost finalizată, carosabilul adus la starea inițială și semnalizarea retrasă.")
            ]),

        // 4 Resolved reports by Citizen D (elena.vasilescu)
        new(
            DemoCitizen5Email,
            "Străzi / Alei / Trotuare / Poduri",
            "Borduri dislocate la intrarea în pasajul pietonal de la Piața Obor.",
            3,
            44.449400m,
            26.124300m,
            [DemoCitizen2Email],
            [
                ("InReview", "Echipa tehnică a constatat degradarea aliniamentului de borduri."),
                ("InProgress", "Se refac fundația de beton și montajul bordurilor noi."),
                ("Resolved", "Bordurile au fost montate și rosturile au fost etanșate corespunzător.")
            ]),
        new(
            DemoCitizen5Email,
            "Iluminat public",
            "Corp de iluminat cu senzor defect pe aleea secundară din Parcul Carol.",
            2,
            44.415800m,
            26.096400m,
            [DemoCitizen1Email, DemoCitizen2Email],
            [
                ("InReview", "Verificare programată pentru circuitul de iluminat din parc."),
                ("InProgress", "Se înlocuiește senzorul crepuscular și modulul de alimentare."),
                ("Resolved", "Corpul de iluminat funcționează normal în regim automat.")
            ]),
        new(
            DemoCitizen5Email,
            "Salubritate",
            "Coșuri stradale deteriorate în stația STB de pe Bulevardul Iuliu Maniu.",
            2,
            44.434200m,
            26.038500m,
            [DemoCitizen2Email, DemoCitizen3Email],
            [
                ("InReview", "Solicitarea a fost aprobată pentru înlocuirea coșurilor stradale."),
                ("InProgress", "Echipa montează recipiente metalice noi ancorate în beton."),
                ("Resolved", "Coșurile stradale au fost înlocuite și zona a fost curățată.")
            ]),
        new(
            DemoCitizen5Email,
            "Mobilier urban",
            "Gard metalic de protecție îndoit lângă locul de joacă din Parcul Titan.",
            3,
            44.422600m,
            26.153800m,
            [DemoCitizen1Email],
            [
                ("InReview", "Inspectorii au verificat stabilitatea panourilor de gard."),
                ("InProgress", "Panoul deteriorat este înlocuit și vopsit anticoroziv."),
                ("Resolved", "Împrejmuirea locului de joacă a fost remediată complet.")
            ])
    ];

    public static async Task<bool> ApplyAdminPasswordOverrideAsync(
        CityHeroDbContext db,
        IPasswordService passwordService,
        string? adminPassword,
        ILogger logger,
        CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(adminPassword))
        {
            return false;
        }

        if (adminPassword.Length < 8)
        {
            logger.LogWarning("ADMIN_SEED_PASSWORD was ignored because it is shorter than 8 characters.");
            return false;
        }

        var admin = await db.Users.FirstOrDefaultAsync(u => u.Email == AdminEmail, ct);
        if (admin is null)
        {
            logger.LogWarning("Admin account {AdminEmail} was not found for password override.", AdminEmail);
            return false;
        }

        if (!passwordService.VerifyPassword(admin, admin.PasswordHash, adminPassword))
        {
            admin.PasswordHash = passwordService.HashPassword(admin, adminPassword);
            await db.SaveChangesAsync(ct);
            logger.LogInformation("Updated seeded administrator password from ADMIN_SEED_PASSWORD.");
        }

        return true;
    }

    public static async Task<Epic1SeedResult> SeedAsync(
        CityHeroDbContext db,
        IUserRepository userRepository,
        IReportRepository reportRepository,
        IPasswordService passwordService,
        string? demoPassword,
        ILogger logger,
        CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(demoPassword) || demoPassword.Length < 8)
        {
            const string msg = "Skipping EPIC 1 demo seed: DEMO_SEED_PASSWORD must be provided via environment with at least 8 characters.";
            logger.LogWarning(msg);
            return new Epic1SeedResult(false, msg, 0, 0, 0);
        }

        var usersCreated = 0;
        var reportsCreated = 0;
        var actionsCreated = 0;

        var usersByEmail = new Dictionary<string, User>(StringComparer.OrdinalIgnoreCase);

        var existingCitizen1 = await userRepository.GetByEmailWithInstitutionAsync(DemoCitizen1Email, ct);
        if (existingCitizen1 is not null)
        {
            usersByEmail[DemoCitizen1Email] = existingCitizen1;
        }

        async Task<User> EnsureCitizenAsync(string email, string fullName)
        {
            var existing = await userRepository.GetByEmailWithInstitutionAsync(email, ct);
            if (existing is not null)
            {
                usersByEmail[email] = existing;
                return existing;
            }

            var user = new User
            {
                RoleCode = "Citizen",
                FullName = fullName,
                Email = email
            };
            user.PasswordHash = passwordService.HashPassword(user, demoPassword);
            var created = await userRepository.CreateCitizenAsync(user, ct);
            usersCreated++;
            usersByEmail[email] = created;
            return created;
        }

        async Task<User> EnsureAuthorityAsync(
            string email,
            string fullName,
            string institutionName,
            string fiscalCode,
            bool approve)
        {
            var existing = await userRepository.GetByEmailWithInstitutionAsync(email, ct);
            if (existing is null)
            {
                var tempUser = new User { Email = email, FullName = fullName, RoleCode = "Authority" };
                var hash = passwordService.HashPassword(tempUser, demoPassword);
                existing = await userRepository.RegisterAuthorityAsync(
                    fullName, email, hash, institutionName, fiscalCode, ct);
                usersCreated++;
            }

            if (approve && existing.InstitutionMember is not null && existing.InstitutionMember.ApprovedAt is null)
            {
                existing.InstitutionMember.ApprovedAt = DateTime.UtcNow;
                await db.SaveChangesAsync(ct);
            }

            usersByEmail[email] = existing;
            return existing;
        }

        await EnsureCitizenAsync(DemoCitizen2Email, "Andrei Ionescu");
        await EnsureCitizenAsync(DemoCitizen3Email, "Maria Stan");
        await EnsureCitizenAsync(DemoCitizen4Email, "Dan Popescu");
        await EnsureCitizenAsync(DemoCitizen5Email, "Elena Vasilescu");

        var approvedAuthority = await EnsureAuthorityAsync(
            ApprovedAuthorityEmail,
            "Elena Dumitrescu",
            "Primăria Municipiului București",
            "4267117",
            approve: true);

        // Assign PMB to Sectors 1-5 so Sector 6 stays open for demonstrating automatic email fallback.
        if (approvedAuthority.InstitutionMember is not null)
        {
            var pmbId = approvedAuthority.InstitutionMember.InstitutionId;
            var hasConfiguredZones = await db.InstitutionZones.AnyAsync(iz => iz.InstitutionId == pmbId, ct);
            if (!hasConfiguredZones)
            {
                var sector1To5Ids = await db.CoverageZones
                    .Where(z => z.Code == "BUC_S1" || z.Code == "BUC_S2" || z.Code == "BUC_S3" || z.Code == "BUC_S4" || z.Code == "BUC_S5")
                    .Select(z => z.Id)
                    .ToListAsync(ct);

                foreach (var zoneId in sector1To5Ids)
                {
                    db.InstitutionZones.Add(new InstitutionZone { InstitutionId = pmbId, ZoneId = zoneId });
                }

                await db.SaveChangesAsync(ct);
            }
        }

        await EnsureAuthorityAsync(
            PendingInvalidAuthorityEmail,
            "Ion Test",
            "Asociația Fictivă Test",
            "00000001",
            approve: false);

        var categoriesByName = await db.Categories
            .AsNoTracking()
            .ToDictionaryAsync(c => c.Name, c => c.Id, StringComparer.OrdinalIgnoreCase, ct);

        foreach (var fixture in ReportFixtures)
        {
            if (!categoriesByName.TryGetValue(fixture.CategoryName, out var categoryId))
            {
                continue;
            }

            if (!usersByEmail.TryGetValue(fixture.AuthorEmail, out var author))
            {
                continue;
            }

            var existingReport = await db.Reports
                .AsNoTracking()
                .FirstOrDefaultAsync(r => r.Description == fixture.Description, ct);

            int reportId;
            if (existingReport is null)
            {
                var created = await reportRepository.CreateReportAsync(
                    author.Id,
                    categoryId,
                    fixture.Description,
                    fixture.Severity,
                    fixture.Latitude,
                    fixture.Longitude,
                    photoPath: null,
                    ct);
                reportId = created.Id;
                reportsCreated++;
                actionsCreated++;
            }
            else
            {
                reportId = existingReport.Id;
            }

            var currentDetails = await reportRepository.GetByIdAsync(reportId, ct);
            if (currentDetails is null)
            {
                continue;
            }

            if (currentDetails.Status is "Registered" or "InReview" or "InProgress")
            {
                foreach (var voterEmail in fixture.VoterEmails)
                {
                    if (!usersByEmail.TryGetValue(voterEmail, out var voter) || voter.Id == author.Id)
                    {
                        continue;
                    }

                    if (!await reportRepository.HasUserVotedAsync(voter.Id, reportId, ct))
                    {
                        await reportRepository.AddVoteActionAsync(voter.Id, reportId, "Confirm", ct);
                        actionsCreated++;
                    }
                }
            }

            var statusOrder = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase)
            {
                ["Registered"] = 0,
                ["InReview"] = 1,
                ["InProgress"] = 2,
                ["Resolved"] = 3
            };

            var currentRank = statusOrder.GetValueOrDefault(currentDetails.Status, 99);
            foreach (var (targetStatus, note) in fixture.Transitions)
            {
                var targetRank = statusOrder.GetValueOrDefault(targetStatus, -1);
                if (targetRank > currentRank)
                {
                    await reportRepository.AddStatusChangeActionAsync(
                        approvedAuthority.Id,
                        reportId,
                        targetStatus,
                        note,
                        ct);
                    actionsCreated++;
                    currentRank = targetRank;
                }
            }
        }

        // Confirm only lower-severity migration reports so every open seeded report stays <= 40 Heat Score.
        if (usersByEmail.TryGetValue(DemoCitizen1Email, out var citizen1) &&
            usersByEmail.TryGetValue(DemoCitizen3Email, out var citizen3))
        {
            var citizen1Reports = await reportRepository.GetByAuthorAsync(citizen1.Id, ct);
            foreach (var rep in citizen1Reports.Where(r => r.Status == "Registered" && r.Severity <= 3))
            {
                if (!await reportRepository.HasUserVotedAsync(citizen3.Id, rep.Id, ct))
                {
                    await reportRepository.AddVoteActionAsync(citizen3.Id, rep.Id, "Confirm", ct);
                    actionsCreated++;
                }
            }
        }

        if (reportsCreated > 0)
        {
            // Backdate seeded demo reports by 5 days (still inside the 30-day City Health window)
            // so demo citizens start with all 5 daily submission slots available.
            var seededDescriptions = ReportFixtures.Select(f => f.Description).ToList();
            var seededReportIds = await db.Reports
                .AsNoTracking()
                .Where(r => seededDescriptions.Contains(r.Description))
                .Select(r => r.Id)
                .ToListAsync(ct);

            if (seededReportIds.Count > 0)
            {
                var backdated = DateTime.UtcNow.AddDays(-5);
                await using var tx = await db.Database.BeginTransactionAsync(ct);
                await db.Database.ExecuteSqlRawAsync("DISABLE TRIGGER trActions_NoChange ON Actions;", ct);
                try
                {
                    await db.Actions
                        .Where(a => seededReportIds.Contains(a.ReportId))
                        .ExecuteUpdateAsync(s => s.SetProperty(a => a.CreatedAt, backdated), ct);
                }
                finally
                {
                    await db.Database.ExecuteSqlRawAsync("ENABLE TRIGGER trActions_NoChange ON Actions;", ct);
                }

                await tx.CommitAsync(ct);
            }
        }

        logger.LogInformation(
            "EPIC 1 demo seed finished: +{Users} users, +{Reports} reports, +{Actions} actions.",
            usersCreated, reportsCreated, actionsCreated);

        return new Epic1SeedResult(
            true,
            $"EPIC 1 demo seed complete (+{usersCreated} users, +{reportsCreated} reports, +{actionsCreated} actions).",
            usersCreated,
            reportsCreated,
            actionsCreated);
    }
}
