using System.Data;
using System.Net.Sockets;
using CityHero.Data.Entities;
using CityHero.Services;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.Configuration;

namespace CityHero.Tests;

internal sealed class Sprint2SqlServerFactAttribute : FactAttribute
{
    public Sprint2SqlServerFactAttribute()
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

public class Sprint2DbIntegrationTests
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

    private static async Task<int> GetFirstCategoryIdAsync(SqlConnection conn, SqlTransaction? tx = null)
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
        cmd.Parameters.AddWithValue("@Email", $"s2.{suffix}@test.local");
        return Convert.ToInt32(await cmd.ExecuteScalarAsync());
    }

    private static async Task<int> CallCreateReportAsync(
        SqlConnection conn,
        SqlTransaction tx,
        int userId,
        int categoryId,
        string description,
        byte severity = 3,
        decimal latitude = 44.430000m,
        decimal longitude = 26.100000m,
        string? photoPath = null)
    {
        await using var cmd = new SqlCommand("usp_CreateReport", conn, tx)
        {
            CommandType = CommandType.StoredProcedure
        };
        cmd.Parameters.AddWithValue("@UserId", userId);
        cmd.Parameters.AddWithValue("@CategoryId", categoryId);
        cmd.Parameters.AddWithValue("@Description", description);
        cmd.Parameters.AddWithValue("@Severity", severity);
        cmd.Parameters.AddWithValue("@Latitude", latitude);
        cmd.Parameters.AddWithValue("@Longitude", longitude);
        cmd.Parameters.AddWithValue("@PhotoPath", (object?)photoPath ?? DBNull.Value);

        var outId = new SqlParameter("@ReportId", SqlDbType.Int)
        {
            Direction = ParameterDirection.Output
        };
        cmd.Parameters.Add(outId);

        await cmd.ExecuteNonQueryAsync();
        return Convert.ToInt32(outId.Value);
    }

    private static async Task SafeRollbackAsync(SqlTransaction tx)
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
            // Already rolled back by SQL Server
        }
    }

    [Sprint2SqlServerFact]
    public async Task SeededDemoCitizen_AndSampleReports_AppearInViewsAndVerifyPassword()
    {
        await using var conn = new SqlConnection(ConnectionString);
        await conn.OpenAsync();

        int citizenId;
        string passwordHash;
        await using (var userCmd = new SqlCommand(
            "SELECT Id, PasswordHash FROM Users WHERE Email = N'citizen@cityhero.ro' AND RoleCode = 'Citizen';",
            conn))
        await using (var reader = await userCmd.ExecuteReaderAsync())
        {
            Assert.True(await reader.ReadAsync(), "Expected Sprint 2 seeded citizen@cityhero.ro user.");
            citizenId = reader.GetInt32(0);
            passwordHash = reader.GetString(1);
        }

        var passwordService = new PasswordService();
        Assert.True(passwordService.VerifyPassword(
            new User { Id = citizenId, Email = "citizen@cityhero.ro", RoleCode = "Citizen" },
            passwordHash,
            "Citizen123!"));

        await using (var detailsCmd = new SqlCommand(
            "SELECT COUNT(*) FROM vReportDetails WHERE AuthorId = @UserId AND Status = 'Registered';",
            conn))
        {
            detailsCmd.Parameters.AddWithValue("@UserId", citizenId);
            var seededReports = Convert.ToInt32(await detailsCmd.ExecuteScalarAsync());
            Assert.True(seededReports >= 3, $"Expected at least 3 seeded reports, found {seededReports}.");
        }

        await using (var scoresCmd = new SqlCommand(
            "SELECT CreatedReports, Xp, Level FROM vUserScores WHERE UserId = @UserId;",
            conn))
        {
            scoresCmd.Parameters.AddWithValue("@UserId", citizenId);
            await using var reader = await scoresCmd.ExecuteReaderAsync();
            Assert.True(await reader.ReadAsync());
            var createdReports = reader.GetInt32(0);
            var xp = reader.GetInt32(1);
            var level = reader.GetInt32(2);
            Assert.True(createdReports >= 3);
            Assert.Equal(createdReports * 10, xp);
            Assert.Equal(xp / 100 + 1, level);
        }
    }

    [Sprint2SqlServerFact]
    public async Task CreateReport_AtomicallyInsertsReportAndCreateAction_AndPopulatesViews()
    {
        await using var conn = new SqlConnection(ConnectionString);
        await conn.OpenAsync();
        await using var tx = (SqlTransaction)await conn.BeginTransactionAsync();

        try
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var userId = await InsertCitizenAsync(conn, tx, Guid.NewGuid().ToString("N")[..8]);

            var reportId = await CallCreateReportAsync(
                conn, tx, userId, catId,
                "Groapă adâncă pe strada test din sectorul 1.",
                severity: 4,
                latitude: 44.441234m,
                longitude: 26.095678m);

            Assert.True(reportId > 0);

            await using (var detailsCmd = new SqlCommand(
                "SELECT CategoryId, CategoryName, Severity, AuthorId, Status FROM vReportDetails WHERE Id = @Id;",
                conn, tx))
            {
                detailsCmd.Parameters.AddWithValue("@Id", reportId);
                await using var reader = await detailsCmd.ExecuteReaderAsync();
                Assert.True(await reader.ReadAsync());
                Assert.Equal(catId, reader.GetInt32(0));
                Assert.False(string.IsNullOrWhiteSpace(reader.GetString(1)));
                Assert.Equal((byte)4, reader.GetByte(2));
                Assert.Equal(userId, reader.GetInt32(3));
                Assert.Equal("Registered", reader.GetString(4));
            }

            await using (var scoreCmd = new SqlCommand(
                "SELECT CreatedReports, Xp, Level FROM vUserScores WHERE UserId = @UserId;",
                conn, tx))
            {
                scoreCmd.Parameters.AddWithValue("@UserId", userId);
                await using var reader = await scoreCmd.ExecuteReaderAsync();
                Assert.True(await reader.ReadAsync());
                Assert.Equal(1, reader.GetInt32(0));
                Assert.Equal(10, reader.GetInt32(1));
                Assert.Equal(1, reader.GetInt32(2));
            }
        }
        finally
        {
            await SafeRollbackAsync(tx);
        }
    }

    [Sprint2SqlServerFact]
    public async Task CreateReport_Enforces5ReportsPerDayLimit()
    {
        await using var conn = new SqlConnection(ConnectionString);
        await conn.OpenAsync();
        await using var tx = (SqlTransaction)await conn.BeginTransactionAsync();

        try
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var userId = await InsertCitizenAsync(conn, tx, Guid.NewGuid().ToString("N")[..8]);

            for (var i = 1; i <= 5; i++)
            {
                var id = await CallCreateReportAsync(
                    conn, tx, userId, catId,
                    $"Sesizare validă numărul {i} pentru testul limitei zilnice.",
                    latitude: 44.430000m + i * 0.001m);
                Assert.True(id > 0);
            }

            var ex = await Assert.ThrowsAsync<SqlException>(() =>
                CallCreateReportAsync(
                    conn, tx, userId, catId,
                    "A șasea sesizare din aceeași zi trebuie respinsă."));

            Assert.Equal(50019, ex.Number);
        }
        finally
        {
            await SafeRollbackAsync(tx);
        }
    }

    [Sprint2SqlServerFact]
    public async Task CreateReport_RejectsNonCitizenRole()
    {
        await using var conn = new SqlConnection(ConnectionString);
        await conn.OpenAsync();
        await using var tx = (SqlTransaction)await conn.BeginTransactionAsync();

        try
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var suffix = Guid.NewGuid().ToString("N")[..8];

            await using var regCmd = new SqlCommand("usp_RegisterAuthority", conn, tx)
            {
                CommandType = CommandType.StoredProcedure
            };
            regCmd.Parameters.AddWithValue("@FullName", "Test Authority");
            regCmd.Parameters.AddWithValue("@Email", $"auth.{suffix}@test.local");
            regCmd.Parameters.AddWithValue("@PasswordHash", "test-hash-placeholder");
            regCmd.Parameters.AddWithValue("@InstitutionName", "Primăria Test");
            regCmd.Parameters.AddWithValue("@FiscalCode", "98765432");
            var outUserId = new SqlParameter("@UserId", SqlDbType.Int) { Direction = ParameterDirection.Output };
            regCmd.Parameters.Add(outUserId);
            await regCmd.ExecuteNonQueryAsync();

            var authorityId = Convert.ToInt32(outUserId.Value);

            var ex = await Assert.ThrowsAsync<SqlException>(() =>
                CallCreateReportAsync(
                    conn, tx, authorityId, catId,
                    "Autoritatea nu are voie să creeze sesizări."));

            Assert.Equal(50011, ex.Number);
        }
        finally
        {
            await SafeRollbackAsync(tx);
        }
    }

    [Sprint2SqlServerFact]
    public async Task ReportsAndActions_ProhibitDirectUpdateAndDelete()
    {
        await using var conn = new SqlConnection(ConnectionString);
        await conn.OpenAsync();
        await using var tx = (SqlTransaction)await conn.BeginTransactionAsync();

        try
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var userId = await InsertCitizenAsync(conn, tx, Guid.NewGuid().ToString("N")[..8]);
            var reportId = await CallCreateReportAsync(
                conn, tx, userId, catId,
                "Sesizare de test pentru verificarea imutabilității.");

            var updateReportEx = await Assert.ThrowsAsync<SqlException>(async () =>
            {
                await using var cmd = new SqlCommand(
                    "UPDATE Reports SET Description = N'Descriere modificată ilegal' WHERE Id = @Id;",
                    conn, tx);
                cmd.Parameters.AddWithValue("@Id", reportId);
                await cmd.ExecuteNonQueryAsync();
            });
            Assert.Equal(50004, updateReportEx.Number);

            var deleteReportEx = await Assert.ThrowsAsync<SqlException>(async () =>
            {
                await using var cmd = new SqlCommand("DELETE FROM Reports WHERE Id = @Id;", conn, tx);
                cmd.Parameters.AddWithValue("@Id", reportId);
                await cmd.ExecuteNonQueryAsync();
            });
            Assert.Equal(50004, deleteReportEx.Number);

            var updateActionEx = await Assert.ThrowsAsync<SqlException>(async () =>
            {
                await using var cmd = new SqlCommand(
                    "UPDATE Actions SET Note = N'Modificat' WHERE ReportId = @Id;",
                    conn, tx);
                cmd.Parameters.AddWithValue("@Id", reportId);
                await cmd.ExecuteNonQueryAsync();
            });
            Assert.Equal(50004, updateActionEx.Number);

            var deleteActionEx = await Assert.ThrowsAsync<SqlException>(async () =>
            {
                await using var cmd = new SqlCommand("DELETE FROM Actions WHERE ReportId = @Id;", conn, tx);
                cmd.Parameters.AddWithValue("@Id", reportId);
                await cmd.ExecuteNonQueryAsync();
            });
            Assert.Equal(50004, deleteActionEx.Number);
        }
        finally
        {
            await SafeRollbackAsync(tx);
        }
    }

    [Sprint2SqlServerFact]
    public async Task Actions_EnforcesSingleCreateIndex_AndSingleRowInsertRule()
    {
        await using var conn = new SqlConnection(ConnectionString);
        await conn.OpenAsync();
        await using var tx = (SqlTransaction)await conn.BeginTransactionAsync();

        try
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var suffix = Guid.NewGuid().ToString("N")[..8];
            var user1 = await InsertCitizenAsync(conn, tx, suffix + "a");
            var user2 = await InsertCitizenAsync(conn, tx, suffix + "b");
            var reportId = await CallCreateReportAsync(
                conn, tx, user1, catId,
                "Sesizare pentru testarea indexului unic Create.");

            var dupCreateEx = await Assert.ThrowsAsync<SqlException>(async () =>
            {
                await using var cmd = new SqlCommand(
                    "INSERT INTO Actions (UserId, ReportId, Type) VALUES (@UserId, @ReportId, 'Create');",
                    conn, tx);
                cmd.Parameters.AddWithValue("@UserId", user2);
                cmd.Parameters.AddWithValue("@ReportId", reportId);
                await cmd.ExecuteNonQueryAsync();
            });
            Assert.Equal(2601, dupCreateEx.Number);

            var multiRowEx = await Assert.ThrowsAsync<SqlException>(async () =>
            {
                await using var cmd = new SqlCommand(
                    "INSERT INTO Actions (UserId, ReportId, Type) VALUES (@U1, @ReportId, 'Confirm'), (@U2, @ReportId, 'Confirm');",
                    conn, tx);
                cmd.Parameters.AddWithValue("@U1", user1);
                cmd.Parameters.AddWithValue("@U2", user2);
                cmd.Parameters.AddWithValue("@ReportId", reportId);
                await cmd.ExecuteNonQueryAsync();
            });
            Assert.Equal(50010, multiRowEx.Number);
        }
        finally
        {
            await SafeRollbackAsync(tx);
        }
    }

    [Sprint2SqlServerFact]
    public async Task UserScores_DailyCapResetsAcrossDays_AndLevelAdvancesAt100Xp()
    {
        await using var conn = new SqlConnection(ConnectionString);
        await conn.OpenAsync();
        await using var tx = (SqlTransaction)await conn.BeginTransactionAsync();

        try
        {
            var catId = await GetFirstCategoryIdAsync(conn, tx);
            var userId = await InsertCitizenAsync(conn, tx, Guid.NewGuid().ToString("N")[..8]);

            // 5 reports created yesterday (does not count against today's 5/day cap)
            for (var i = 1; i <= 5; i++)
            {
                await using var cmd = new SqlCommand(
                    """
                    INSERT INTO Reports (CategoryId, Description, Severity, Latitude, Longitude)
                    VALUES (@CatId, @Desc, 3, 44.430000, 26.100000);
                    DECLARE @Rid int = SCOPE_IDENTITY();
                    INSERT INTO Actions (UserId, ReportId, Type, CreatedAt)
                    VALUES (@UserId, @Rid, 'Create', DATEADD(day, -1, GETDATE()));
                    """,
                    conn, tx);
                cmd.Parameters.AddWithValue("@CatId", catId);
                cmd.Parameters.AddWithValue("@UserId", userId);
                cmd.Parameters.AddWithValue("@Desc", $"Sesizare de ieri numărul {i} pentru testul de nivel.");
                await cmd.ExecuteNonQueryAsync();
            }

            // 5 more reports created today via usp_CreateReport -> 10 total = 100 XP -> Level 2
            for (var i = 1; i <= 5; i++)
            {
                await CallCreateReportAsync(
                    conn, tx, userId, catId,
                    $"Sesizare de azi numărul {i} pentru testul de nivel.");
            }

            await using var scoreCmd = new SqlCommand(
                "SELECT CreatedReports, Xp, Level FROM vUserScores WHERE UserId = @UserId;",
                conn, tx);
            scoreCmd.Parameters.AddWithValue("@UserId", userId);

            await using var reader = await scoreCmd.ExecuteReaderAsync();
            Assert.True(await reader.ReadAsync());
            Assert.Equal(10, reader.GetInt32(0));
            Assert.Equal(100, reader.GetInt32(1));
            Assert.Equal(2, reader.GetInt32(2));
        }
        finally
        {
            await SafeRollbackAsync(tx);
        }
    }
}
