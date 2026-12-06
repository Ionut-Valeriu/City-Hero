using System.Data;
using System.Net.Sockets;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.Configuration;

namespace CityHero.Tests;

internal sealed class Sprint3SqlServerFactAttribute : FactAttribute
{
    public Sprint3SqlServerFactAttribute()
    {
        if (!IsSqlServerReachable())
        {
            Skip = "SQL Server is not reachable on 127.0.0.1:1433 (start via docker compose up -d).";
        }
    }

    private static bool IsSqlServerReachable()
    {
        try
        {
            using var tcp = new TcpClient();
            var task = tcp.ConnectAsync("127.0.0.1", 1433);
            return task.Wait(TimeSpan.FromMilliseconds(500)) && tcp.Connected;
        }
        catch
        {
            return false;
        }
    }
}

public class Sprint3DbIntegrationTests
{
    private static readonly string ConnectionString = ResolveConnectionString();

    private static string ResolveConnectionString()
    {
        var env = Environment.GetEnvironmentVariable("ConnectionStrings__DefaultConnection");
        if (!string.IsNullOrWhiteSpace(env))
        {
            return env;
        }

        var appSettingsPath = Path.GetFullPath(
            Path.Combine(AppContext.BaseDirectory, "..", "..", "..", "..", "CityHero", "appsettings.json"));

        if (File.Exists(appSettingsPath))
        {
            var config = new ConfigurationBuilder()
                .AddJsonFile(appSettingsPath, optional: true)
                .Build();
            var configured = config.GetConnectionString("DefaultConnection");
            if (!string.IsNullOrWhiteSpace(configured))
            {
                return configured;
            }
        }

        return "Server=127.0.0.1,1433;Database=CityHeroDB;User Id=sa;Password=YourStrong@Passw0rd;TrustServerCertificate=True;";
    }

    private static async Task RunInRollbackTxAsync(Func<SqlConnection, SqlTransaction, Task> action)
    {
        await using var conn = new SqlConnection(ConnectionString);
        await conn.OpenAsync();
        await using var tx = (SqlTransaction)await conn.BeginTransactionAsync();

        try
        {
            await action(conn, tx);
        }
        finally
        {
            try
            {
                if (tx.Connection is not null)
                {
                    await tx.RollbackAsync();
                }
            }
            catch (InvalidOperationException)
            {
                // Already rolled back by SQL Server when a trigger executed THROW.
            }
        }
    }

    private static async Task<int> GetFirstCategoryIdAsync(SqlConnection conn, SqlTransaction tx)
    {
        await using var cmd = new SqlCommand("SELECT MIN(Id) FROM Categories;", conn, tx);
        return Convert.ToInt32(await cmd.ExecuteScalarAsync());
    }

    private static async Task<int> InsertCitizenAsync(SqlConnection conn, SqlTransaction tx, string suffix)
    {
        await using var cmd = new SqlCommand(
            """
            INSERT INTO Users (RoleCode, FullName, Email, PasswordHash)
            VALUES ('Citizen', N'Test Citizen', @Email, N'test-hash-placeholder');
            SELECT CAST(SCOPE_IDENTITY() AS int);
            """,
            conn,
            tx);
        cmd.Parameters.AddWithValue("@Email", $"s3.{suffix}@test.local");
        return Convert.ToInt32(await cmd.ExecuteScalarAsync());
    }

    private static async Task<int> RegisterAuthorityAsync(
        SqlConnection conn,
        SqlTransaction tx,
        string suffix,
        string cif,
        string institutionName = "Primăria Test Sprint 3",
        bool approve = false)
    {
        await using var cmd = new SqlCommand("usp_RegisterAuthority", conn, tx)
        {
            CommandType = CommandType.StoredProcedure
        };
        cmd.Parameters.AddWithValue("@FullName", "Test Authority");
        cmd.Parameters.AddWithValue("@Email", $"s3.auth.{suffix}@test.local");
        cmd.Parameters.AddWithValue("@PasswordHash", "test-hash-placeholder");
        cmd.Parameters.AddWithValue("@InstitutionName", institutionName);
        cmd.Parameters.AddWithValue("@FiscalCode", cif);
        var outId = new SqlParameter("@UserId", SqlDbType.Int) { Direction = ParameterDirection.Output };
        cmd.Parameters.Add(outId);
        await cmd.ExecuteNonQueryAsync();

        var authorityId = Convert.ToInt32(outId.Value);

        if (approve)
        {
            await using var approveCmd = new SqlCommand(
                "UPDATE InstitutionMembers SET ApprovedAt = GETDATE() WHERE UserId = @UserId;",
                conn,
                tx);
            approveCmd.Parameters.AddWithValue("@UserId", authorityId);
            await approveCmd.ExecuteNonQueryAsync();
        }

        return authorityId;
    }

    private static async Task<int> CallCreateReportAsync(
        SqlConnection conn,
        SqlTransaction tx,
        int userId,
        int categoryId,
        string description,
        byte severity = 3)
    {
        await using var cmd = new SqlCommand("usp_CreateReport", conn, tx)
        {
            CommandType = CommandType.StoredProcedure
        };
        cmd.Parameters.AddWithValue("@UserId", userId);
        cmd.Parameters.AddWithValue("@CategoryId", categoryId);
        cmd.Parameters.AddWithValue("@Description", description);
        cmd.Parameters.AddWithValue("@Severity", severity);
        cmd.Parameters.AddWithValue("@Latitude", 44.430000m);
        cmd.Parameters.AddWithValue("@Longitude", 26.100000m);
        cmd.Parameters.AddWithValue("@PhotoPath", DBNull.Value);
        var outId = new SqlParameter("@ReportId", SqlDbType.Int) { Direction = ParameterDirection.Output };
        cmd.Parameters.Add(outId);
        await cmd.ExecuteNonQueryAsync();
        return Convert.ToInt32(outId.Value);
    }

    private static async Task InsertActionAsync(
        SqlConnection conn,
        SqlTransaction tx,
        int userId,
        int reportId,
        string type,
        string? newStatus = null,
        string? note = null)
    {
        await using var cmd = new SqlCommand(
            """
            INSERT INTO Actions (UserId, ReportId, Type, NewStatus, Note)
            VALUES (@UserId, @ReportId, @Type, @NewStatus, @Note);
            """,
            conn,
            tx);
        cmd.Parameters.AddWithValue("@UserId", userId);
        cmd.Parameters.AddWithValue("@ReportId", reportId);
        cmd.Parameters.AddWithValue("@Type", type);
        cmd.Parameters.AddWithValue("@NewStatus", (object?)newStatus ?? DBNull.Value);
        cmd.Parameters.AddWithValue("@Note", (object?)note ?? DBNull.Value);
        await cmd.ExecuteNonQueryAsync();
    }

    [Sprint3SqlServerFact]
    public async Task VotingRules_BlockSelfVote_AndNonCitizenVote()
    {
        // Author voting on own report -> 50017
        await RunInRollbackTxAsync(async (conn, tx) =>
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var author = await InsertCitizenAsync(conn, tx, Guid.NewGuid().ToString("N")[..8]);
            var reportId = await CallCreateReportAsync(conn, tx, author, catId, "Sesizare de test pentru auto-votare.");

            var ex = await Assert.ThrowsAsync<SqlException>(() =>
                InsertActionAsync(conn, tx, author, reportId, "Confirm"));
            Assert.Equal(50017, ex.Number);
        });

        // Authority trying to vote -> 50011
        await RunInRollbackTxAsync(async (conn, tx) =>
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var run = Guid.NewGuid().ToString("N")[..8];
            var author = await InsertCitizenAsync(conn, tx, run + "a");
            var authority = await RegisterAuthorityAsync(conn, tx, run, "11223344", approve: true);
            var reportId = await CallCreateReportAsync(conn, tx, author, catId, "Sesizare de test pentru rol votant.");

            var ex = await Assert.ThrowsAsync<SqlException>(() =>
                InsertActionAsync(conn, tx, authority, reportId, "Confirm"));
            Assert.Equal(50011, ex.Number);
        });
    }

    [Sprint3SqlServerFact]
    public async Task VotingRules_EnforceSingleVotePerUser_AndNoNoteConstraint()
    {
        await RunInRollbackTxAsync(async (conn, tx) =>
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var run = Guid.NewGuid().ToString("N")[..8];
            var author = await InsertCitizenAsync(conn, tx, run + "a");
            var voter = await InsertCitizenAsync(conn, tx, run + "b");
            var voter2 = await InsertCitizenAsync(conn, tx, run + "c");
            var reportId = await CallCreateReportAsync(conn, tx, author, catId, "Sesizare de test pentru vot unic.");

            // Valid Confirm succeeds
            await InsertActionAsync(conn, tx, voter, reportId, "Confirm");

            // Duplicate Confirm -> 2601 (UX_Actions_Vote)
            var dupEx = await Assert.ThrowsAsync<SqlException>(() =>
                InsertActionAsync(conn, tx, voter, reportId, "Confirm"));
            Assert.Equal(2601, dupEx.Number);

            // Deny after Confirm -> 2601 (UX_Actions_Vote)
            var flipEx = await Assert.ThrowsAsync<SqlException>(() =>
                InsertActionAsync(conn, tx, voter, reportId, "Deny"));
            Assert.Equal(2601, flipEx.Number);

            // Vote with Note -> 547 (CK_Actions_Note)
            var noteEx = await Assert.ThrowsAsync<SqlException>(() =>
                InsertActionAsync(conn, tx, voter2, reportId, "Confirm", note: "Nu e permisă nota"));
            Assert.Equal(547, noteEx.Number);
        });
    }

    [Sprint3SqlServerFact]
    public async Task StatusLifecycle_RejectsUnapprovedAuthority_WrongRole_MissingNote_AndIllegalJumps()
    {
        // Unapproved authority -> 50012
        await RunInRollbackTxAsync(async (conn, tx) =>
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var run = Guid.NewGuid().ToString("N")[..8];
            var author = await InsertCitizenAsync(conn, tx, run + "a");
            var authority = await RegisterAuthorityAsync(conn, tx, run, "22334451", approve: false);
            var reportId = await CallCreateReportAsync(conn, tx, author, catId, "Sesizare test autoritate neaprobată.");

            var ex = await Assert.ThrowsAsync<SqlException>(() =>
                InsertActionAsync(conn, tx, authority, reportId, "StatusChange", "InReview", "Preluat"));
            Assert.Equal(50012, ex.Number);
        });

        // Citizen attempting StatusChange -> 50011
        await RunInRollbackTxAsync(async (conn, tx) =>
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var run = Guid.NewGuid().ToString("N")[..8];
            var author = await InsertCitizenAsync(conn, tx, run + "a");
            var otherCitizen = await InsertCitizenAsync(conn, tx, run + "b");
            var reportId = await CallCreateReportAsync(conn, tx, author, catId, "Sesizare test cetățean status.");

            var ex = await Assert.ThrowsAsync<SqlException>(() =>
                InsertActionAsync(conn, tx, otherCitizen, reportId, "StatusChange", "InReview", "Preluat"));
            Assert.Equal(50011, ex.Number);
        });

        // StatusChange without Note -> 547 (CK_Actions_Note)
        await RunInRollbackTxAsync(async (conn, tx) =>
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var run = Guid.NewGuid().ToString("N")[..8];
            var author = await InsertCitizenAsync(conn, tx, run + "a");
            var authority = await RegisterAuthorityAsync(conn, tx, run, "22334452", approve: true);
            var reportId = await CallCreateReportAsync(conn, tx, author, catId, "Sesizare test notă obligatorie.");

            var ex = await Assert.ThrowsAsync<SqlException>(() =>
                InsertActionAsync(conn, tx, authority, reportId, "StatusChange", "InReview", note: null));
            Assert.Equal(547, ex.Number);
        });

        // Skipping Registered -> Resolved -> 50016
        await RunInRollbackTxAsync(async (conn, tx) =>
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var run = Guid.NewGuid().ToString("N")[..8];
            var author = await InsertCitizenAsync(conn, tx, run + "a");
            var authority = await RegisterAuthorityAsync(conn, tx, run, "22334453", approve: true);
            var reportId = await CallCreateReportAsync(conn, tx, author, catId, "Sesizare test sărire status.");

            var ex = await Assert.ThrowsAsync<SqlException>(() =>
                InsertActionAsync(conn, tx, authority, reportId, "StatusChange", "Resolved", "Sărit"));
            Assert.Equal(50016, ex.Number);
        });

        // Repeating InReview -> InReview -> 50016
        await RunInRollbackTxAsync(async (conn, tx) =>
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var run = Guid.NewGuid().ToString("N")[..8];
            var author = await InsertCitizenAsync(conn, tx, run + "a");
            var authority = await RegisterAuthorityAsync(conn, tx, run, "22334454", approve: true);
            var reportId = await CallCreateReportAsync(conn, tx, author, catId, "Sesizare test repetare status.");

            await InsertActionAsync(conn, tx, authority, reportId, "StatusChange", "InReview", "Preluat");
            var ex = await Assert.ThrowsAsync<SqlException>(() =>
                InsertActionAsync(conn, tx, authority, reportId, "StatusChange", "InReview", "Din nou"));
            Assert.Equal(50016, ex.Number);
        });
    }

    [Sprint3SqlServerFact]
    public async Task StatusLifecycle_TracksSequentialHistory_AndBlocksVotingAfterResolved()
    {
        await RunInRollbackTxAsync(async (conn, tx) =>
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var run = Guid.NewGuid().ToString("N")[..8];
            var author = await InsertCitizenAsync(conn, tx, run + "a");
            var voter = await InsertCitizenAsync(conn, tx, run + "b");
            var authority = await RegisterAuthorityAsync(
                conn, tx, run, "22334455", institutionName: "Primăria Sector 3", approve: true);

            var reportId = await CallCreateReportAsync(
                conn, tx, author, catId,
                "Sesizare de test pentru ciclul complet de statusuri.",
                severity: 4);

            await InsertActionAsync(conn, tx, authority, reportId, "StatusChange", "InReview", "Preluat în analiză");
            await InsertActionAsync(conn, tx, authority, reportId, "StatusChange", "InProgress", "Echipă trimisă");
            await InsertActionAsync(conn, tx, authority, reportId, "StatusChange", "Resolved", "Groapă asfaltată");

            // Verify vReportHistory BEFORE triggering rollback via negative check
            var statuses = new List<string>();
            var institutions = new List<string?>();
            await using (var histCmd = new SqlCommand(
                "SELECT Status, InstitutionName FROM vReportHistory WHERE ReportId = @Id ORDER BY Id ASC;",
                conn, tx))
            {
                histCmd.Parameters.AddWithValue("@Id", reportId);
                await using var reader = await histCmd.ExecuteReaderAsync();
                while (await reader.ReadAsync())
                {
                    statuses.Add(reader.GetString(0));
                    institutions.Add(reader.IsDBNull(1) ? null : reader.GetString(1));
                }
            }

            Assert.Equal(["Registered", "InReview", "InProgress", "Resolved"], statuses);
            Assert.Null(institutions[0]);
            Assert.Equal("Primăria Sector 3", institutions[1]);
            Assert.Equal("Primăria Sector 3", institutions[2]);
            Assert.Equal("Primăria Sector 3", institutions[3]);

            // Voting on Resolved report -> 50015 (aborts/rolls back tx cleanly at end of test)
            var voteResolvedEx = await Assert.ThrowsAsync<SqlException>(() =>
                InsertActionAsync(conn, tx, voter, reportId, "Confirm"));
            Assert.Equal(50015, voteResolvedEx.Number);
        });
    }

    [Sprint3SqlServerFact]
    public async Task StatusLifecycle_SupportsRejectedAndDuplicate_AndExcludesThemFromUserCreatedCount()
    {
        // Verify Rejected and Duplicate are excluded from vUserScores.CreatedReports
        await RunInRollbackTxAsync(async (conn, tx) =>
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var run = Guid.NewGuid().ToString("N")[..8];
            var author = await InsertCitizenAsync(conn, tx, run + "a");
            var voter = await InsertCitizenAsync(conn, tx, run + "b");
            var authority = await RegisterAuthorityAsync(conn, tx, run, "33445566", approve: true);

            var rRejected = await CallCreateReportAsync(conn, tx, author, catId, "Sesizare ce va fi respinsă.");
            var rDuplicate = await CallCreateReportAsync(conn, tx, author, catId, "Sesizare ce va fi duplicat.");

            await InsertActionAsync(conn, tx, authority, rRejected, "StatusChange", "InReview", "Analiză");
            await InsertActionAsync(conn, tx, authority, rRejected, "StatusChange", "Rejected", "Nu se confirmă");

            await InsertActionAsync(conn, tx, authority, rDuplicate, "StatusChange", "InReview", "Analiză");
            await InsertActionAsync(conn, tx, authority, rDuplicate, "StatusChange", "Duplicate", "Deja raportată");

            await using (var scoreCmd = new SqlCommand(
                "SELECT CreatedReports, Xp, Level FROM vUserScores WHERE UserId = @Id;", conn, tx))
            {
                scoreCmd.Parameters.AddWithValue("@Id", author);
                await using var reader = await scoreCmd.ExecuteReaderAsync();
                Assert.True(await reader.ReadAsync());
                Assert.Equal(0, reader.GetInt32(0));
                Assert.Equal(0, reader.GetInt32(1));
                Assert.Equal(1, reader.GetInt32(2));
            }

            // Confirming Rejected report -> 50015
            var exRej = await Assert.ThrowsAsync<SqlException>(() =>
                InsertActionAsync(conn, tx, voter, rRejected, "Confirm"));
            Assert.Equal(50015, exRej.Number);
        });

        // Confirming Duplicate report -> 50015
        await RunInRollbackTxAsync(async (conn, tx) =>
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var run = Guid.NewGuid().ToString("N")[..8];
            var author = await InsertCitizenAsync(conn, tx, run + "a");
            var voter = await InsertCitizenAsync(conn, tx, run + "b");
            var authority = await RegisterAuthorityAsync(conn, tx, run, "33445567", approve: true);

            var rDuplicate = await CallCreateReportAsync(conn, tx, author, catId, "Sesizare marcată duplicat.");
            await InsertActionAsync(conn, tx, authority, rDuplicate, "StatusChange", "InReview", "Analiză");
            await InsertActionAsync(conn, tx, authority, rDuplicate, "StatusChange", "Duplicate", "Deja raportată");

            var exDup = await Assert.ThrowsAsync<SqlException>(() =>
                InsertActionAsync(conn, tx, voter, rDuplicate, "Confirm"));
            Assert.Equal(50015, exDup.Number);
        });
    }

    [Sprint3SqlServerFact]
    public async Task HeatScore_AndUserScores_CalculateVotesClampAndResolutionXp()
    {
        await RunInRollbackTxAsync(async (conn, tx) =>
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var run = Guid.NewGuid().ToString("N")[..8];
            var author = await InsertCitizenAsync(conn, tx, run + "a");
            var v1 = await InsertCitizenAsync(conn, tx, run + "b");
            var v2 = await InsertCitizenAsync(conn, tx, run + "c");
            var v3 = await InsertCitizenAsync(conn, tx, run + "d");
            var authority = await RegisterAuthorityAsync(conn, tx, run, "44556677", approve: true);

            // Report 1: Severity 4 + 2 Confirms + 1 Deny => HeatScore = 40 + (2 - 1)*5 = 45
            var r1 = await CallCreateReportAsync(
                conn, tx, author, catId,
                "Sesizare severitate 4 pentru calcul HeatScore pozitiv.",
                severity: 4);
            await InsertActionAsync(conn, tx, v1, r1, "Confirm");
            await InsertActionAsync(conn, tx, v2, r1, "Confirm");
            await InsertActionAsync(conn, tx, v3, r1, "Deny");

            // Report 2: Severity 1 + 3 Denies => HeatScore = GREATEST(0, 10 - 15) = 0
            var r2 = await CallCreateReportAsync(
                conn, tx, author, catId,
                "Sesizare severitate 1 pentru testarea limitei inferioare HeatScore.",
                severity: 1);
            await InsertActionAsync(conn, tx, v1, r2, "Deny");
            await InsertActionAsync(conn, tx, v2, r2, "Deny");
            await InsertActionAsync(conn, tx, v3, r2, "Deny");

            await using (var heatCmd = new SqlCommand(
                "SELECT Id, Confirmations, Denials, HeatScore FROM vReportDetails WHERE Id IN (@R1, @R2) ORDER BY Id;",
                conn, tx))
            {
                heatCmd.Parameters.AddWithValue("@R1", r1);
                heatCmd.Parameters.AddWithValue("@R2", r2);
                await using var reader = await heatCmd.ExecuteReaderAsync();

                Assert.True(await reader.ReadAsync());
                Assert.Equal(r1, reader.GetInt32(0));
                Assert.Equal(2, reader.GetInt32(1));
                Assert.Equal(1, reader.GetInt32(2));
                Assert.Equal(45, reader.GetInt32(3));

                Assert.True(await reader.ReadAsync());
                Assert.Equal(r2, reader.GetInt32(0));
                Assert.Equal(0, reader.GetInt32(1));
                Assert.Equal(3, reader.GetInt32(2));
                Assert.Equal(0, reader.GetInt32(3));
            }

            // Resolve r1 => Author: Created=2, Votes=0, Resolved=1 => XP = 2*10 + 0*2 + 1*20 = 40
            await InsertActionAsync(conn, tx, authority, r1, "StatusChange", "InReview", "Analiză");
            await InsertActionAsync(conn, tx, authority, r1, "StatusChange", "InProgress", "Lucru");
            await InsertActionAsync(conn, tx, authority, r1, "StatusChange", "Resolved", "Rezolvat");

            await using (var authorScoreCmd = new SqlCommand(
                "SELECT CreatedReports, Votes, ResolvedReports, Xp, Level FROM vUserScores WHERE UserId = @Id;",
                conn, tx))
            {
                authorScoreCmd.Parameters.AddWithValue("@Id", author);
                await using var reader = await authorScoreCmd.ExecuteReaderAsync();
                Assert.True(await reader.ReadAsync());
                Assert.Equal(2, reader.GetInt32(0));
                Assert.Equal(0, reader.GetInt32(1));
                Assert.Equal(1, reader.GetInt32(2));
                Assert.Equal(40, reader.GetInt32(3));
                Assert.Equal(1, reader.GetInt32(4));
            }

            // v1 voted twice (1 Confirm + 1 Deny) => Votes=2, XP=4
            await using (var voterScoreCmd = new SqlCommand(
                "SELECT CreatedReports, Votes, ResolvedReports, Xp, Level FROM vUserScores WHERE UserId = @Id;",
                conn, tx))
            {
                voterScoreCmd.Parameters.AddWithValue("@Id", v1);
                await using var reader = await voterScoreCmd.ExecuteReaderAsync();
                Assert.True(await reader.ReadAsync());
                Assert.Equal(0, reader.GetInt32(0));
                Assert.Equal(2, reader.GetInt32(1));
                Assert.Equal(0, reader.GetInt32(2));
                Assert.Equal(4, reader.GetInt32(3));
                Assert.Equal(1, reader.GetInt32(4));
            }
        });
    }

    [Sprint3SqlServerFact]
    public async Task CityHealth_Computes30DayResolutionPercentageAndVisualTier()
    {
        await RunInRollbackTxAsync(async (conn, tx) =>
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var run = Guid.NewGuid().ToString("N")[..8];
            var author = await InsertCitizenAsync(conn, tx, run + "a");
            var authority = await RegisterAuthorityAsync(conn, tx, run, "55667788", approve: true);

            int baselineHealth;
            string baselineTier;
            await using (var cmd = new SqlCommand("SELECT CityHealth, Tier FROM vCityHealth;", conn, tx))
            await using (var reader = await cmd.ExecuteReaderAsync())
            {
                Assert.True(await reader.ReadAsync());
                baselineHealth = reader.GetInt32(0);
                baselineTier = reader.GetString(1);
            }
            Assert.InRange(baselineHealth, 0, 100);
            Assert.Contains(baselineTier, new[] { "Degraded", "Renovation", "Green" });

            // Create and resolve 4 reports -> CityHealth must increase
            for (var i = 1; i <= 4; i++)
            {
                var rId = await CallCreateReportAsync(
                    conn, tx, author, catId,
                    $"Sesizare #{i} rezolvată pentru testul indicatorului City Health.");
                await InsertActionAsync(conn, tx, authority, rId, "StatusChange", "InReview", "Preluat");
                await InsertActionAsync(conn, tx, authority, rId, "StatusChange", "InProgress", "Lucru");
                await InsertActionAsync(conn, tx, authority, rId, "StatusChange", "Resolved", "Rezolvat");
            }

            await using (var afterCmd = new SqlCommand("SELECT CityHealth, Tier FROM vCityHealth;", conn, tx))
            await using (var reader = await afterCmd.ExecuteReaderAsync())
            {
                Assert.True(await reader.ReadAsync());
                var afterHealth = reader.GetInt32(0);
                var afterTier = reader.GetString(1);
                Assert.True(afterHealth > baselineHealth,
                    $"Expected CityHealth to increase after resolving 4 reports ({baselineHealth} -> {afterHealth}).");
                var expectedTier = afterHealth < 40 ? "Degraded" : afterHealth < 70 ? "Renovation" : "Green";
                Assert.Equal(expectedTier, afterTier);
            }
        });
    }
}
