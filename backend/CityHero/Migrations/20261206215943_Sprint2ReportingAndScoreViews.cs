using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace CityHero.Migrations
{
    /// <inheritdoc />
    public partial class Sprint2ReportingAndScoreViews : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("""
                CREATE TRIGGER trReports_NoChange ON Reports
                INSTEAD OF UPDATE, DELETE
                AS
                BEGIN
                    THROW 50004, 'Reports cannot be modified or deleted.', 1;
                END;
                """);

            migrationBuilder.Sql("""
                CREATE TRIGGER trActions_NoChange ON Actions
                INSTEAD OF UPDATE, DELETE
                AS
                BEGIN
                    THROW 50004, 'The history of a report cannot be modified.', 1;
                END;
                """);

            migrationBuilder.Sql("""
                CREATE TRIGGER trActions_Check ON Actions
                AFTER INSERT
                AS
                BEGIN
                    SET NOCOUNT ON;
                    DECLARE @Id bigint, @UserId int, @ReportId int, @Type varchar(15);
                    DECLARE @Role varchar(20), @Count int;

                    IF (SELECT COUNT(*) FROM inserted) > 1
                        THROW 50010, 'Insert one action at a time.', 1;

                    SELECT @Id = Id, @UserId = UserId, @ReportId = ReportId, @Type = Type
                    FROM inserted;

                    SELECT @Role = RoleCode FROM Users WHERE Id = @UserId;

                    IF (@Type IN ('Create', 'Confirm', 'Deny', 'Contest') AND @Role <> 'Citizen')
                       OR (@Type = 'StatusChange' AND @Role <> 'Authority')
                       OR (@Type IN ('Delete', 'Reopen', 'Uphold') AND @Role <> 'Admin')
                        THROW 50011, 'Your role cannot perform this action.', 1;

                    IF @Type <> 'Create'
                       AND NOT EXISTS (SELECT 1 FROM Actions WHERE ReportId = @ReportId AND Type = 'Create' AND Id < @Id)
                        THROW 50014, 'The report does not exist.', 1;

                    IF @Type = 'Create'
                    BEGIN
                        SELECT @Count = COUNT(*)
                        FROM Actions
                        WHERE UserId = @UserId AND Type = 'Create'
                          AND CAST(CreatedAt AS date) = CAST(GETDATE() AS date);

                        IF @Count > 5
                            THROW 50019, 'You can submit at most 5 reports per day.', 1;
                    END
                END;
                """);

            migrationBuilder.Sql("""
                CREATE PROCEDURE usp_CreateReport
                    @UserId      int,
                    @CategoryId  int,
                    @Description nvarchar(500),
                    @Severity    tinyint,
                    @Latitude    decimal(9,6),
                    @Longitude   decimal(9,6),
                    @PhotoPath   nvarchar(255) = NULL,
                    @ReportId    int OUTPUT
                AS
                BEGIN
                    SET NOCOUNT ON;
                    BEGIN TRY
                        BEGIN TRANSACTION;

                        INSERT INTO Reports (CategoryId, Description, Severity, Latitude, Longitude, PhotoPath)
                        VALUES (@CategoryId, @Description, @Severity, @Latitude, @Longitude, @PhotoPath);

                        SET @ReportId = SCOPE_IDENTITY();

                        INSERT INTO Actions (UserId, ReportId, Type)
                        VALUES (@UserId, @ReportId, 'Create');

                        COMMIT;
                    END TRY
                    BEGIN CATCH
                        IF @@TRANCOUNT > 0 ROLLBACK;
                        THROW;
                    END CATCH
                END;
                """);

            migrationBuilder.Sql("""
                CREATE VIEW vReportStatus AS
                SELECT a.ReportId,
                       CASE a.Type
                            WHEN 'Create' THEN 'Registered'
                            WHEN 'Delete' THEN 'Deleted'
                            WHEN 'Reopen' THEN 'InReview'
                            ELSE a.NewStatus
                       END AS Status,
                       a.CreatedAt AS StatusDate
                FROM Actions a
                WHERE a.Id = (SELECT MAX(b.Id)
                              FROM Actions b
                              WHERE b.ReportId = a.ReportId
                                AND b.Type IN ('Create', 'StatusChange', 'Delete', 'Reopen'));
                """);

            migrationBuilder.Sql("""
                CREATE VIEW vReportDetails AS
                SELECT r.Id,
                       r.CategoryId,
                       c.Name AS CategoryName,
                       r.Description,
                       r.Severity,
                       r.Latitude,
                       r.Longitude,
                       r.PhotoPath,
                       cr.UserId AS AuthorId,
                       cr.CreatedAt,
                       s.Status,
                       s.StatusDate
                FROM Reports r
                JOIN Categories c ON c.Id = r.CategoryId
                JOIN Actions cr ON cr.ReportId = r.Id AND cr.Type = 'Create'
                JOIN vReportStatus s ON s.ReportId = r.Id;
                """);

            migrationBuilder.Sql("""
                CREATE VIEW vUserScores AS
                SELECT x.UserId,
                       x.CreatedReports,
                       x.CreatedReports * 10 AS Xp,
                       (x.CreatedReports * 10) / 100 + 1 AS Level
                FROM (
                    SELECT u.Id AS UserId,
                           (SELECT COUNT(*) FROM vReportDetails d
                            WHERE d.AuthorId = u.Id AND d.Status NOT IN ('Deleted', 'Rejected', 'Duplicate')) AS CreatedReports
                    FROM Users u
                    WHERE u.RoleCode = 'Citizen'
                ) x;
                """);

            migrationBuilder.Sql("""
                IF NOT EXISTS (SELECT 1 FROM Users WHERE Email = N'citizen@cityhero.ro')
                BEGIN
                    INSERT INTO Users (RoleCode, FullName, Email, PasswordHash)
                    VALUES ('Citizen', N'Ion Popescu', N'citizen@cityhero.ro',
                            N'AQAAAAIAAYagAAAAEMkQcBB4tFoUKqAVM1iPz+IWTyQEkqV7YEVnTDrmZsoiQrpXriV3tjG2bJCqQHrl3A==');

                    DECLARE @CitizenId int = SCOPE_IDENTITY();
                    DECLARE @CatRoads int = (SELECT Id FROM Categories WHERE Name = N'Străzi / Alei / Trotuare / Poduri');
                    DECLARE @CatLight int = (SELECT Id FROM Categories WHERE Name = N'Iluminat public');
                    DECLARE @CatWaste int = (SELECT Id FROM Categories WHERE Name = N'Salubritate');
                    DECLARE @ReportId int;

                    IF @CatRoads IS NOT NULL
                        EXEC usp_CreateReport @CitizenId, @CatRoads,
                             N'Groapă adâncă pe carosabil în apropierea intersecției Piața Universității.',
                             4, 44.435500, 26.102500, NULL, @ReportId OUTPUT;

                    IF @CatLight IS NOT NULL
                        EXEC usp_CreateReport @CitizenId, @CatLight,
                             N'Stâlp de iluminat public nefuncțional pe aleea principală din Parcul Cișmigiu.',
                             3, 44.436800, 26.090900, NULL, @ReportId OUTPUT;

                    IF @CatWaste IS NOT NULL
                        EXEC usp_CreateReport @CitizenId, @CatWaste,
                             N'Coșuri de gunoi stradale pline și deșeuri acumulate pe Bulevardul Unirii.',
                             2, 44.426800, 26.106500, NULL, @ReportId OUTPUT;
                END;
                """);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("""
                DROP VIEW IF EXISTS vUserScores;
                DROP VIEW IF EXISTS vReportDetails;
                DROP VIEW IF EXISTS vReportStatus;
                DROP PROCEDURE IF EXISTS usp_CreateReport;
                DROP TRIGGER IF EXISTS trActions_Check;
                DROP TRIGGER IF EXISTS trActions_NoChange;
                DROP TRIGGER IF EXISTS trReports_NoChange;
                """);

            migrationBuilder.Sql("""
                DECLARE @DemoUserId int = (SELECT Id FROM Users WHERE Email = N'citizen@cityhero.ro');
                IF @DemoUserId IS NOT NULL
                BEGIN
                    DECLARE @SeedReportIds TABLE (Id int);
                    INSERT INTO @SeedReportIds (Id)
                    SELECT DISTINCT ReportId FROM Actions WHERE UserId = @DemoUserId AND Type = 'Create';

                    DELETE FROM Actions WHERE ReportId IN (SELECT Id FROM @SeedReportIds) OR UserId = @DemoUserId;
                    DELETE FROM Reports WHERE Id IN (SELECT Id FROM @SeedReportIds);
                    DELETE FROM Users WHERE Id = @DemoUserId;
                END;
                """);
        }
    }
}
