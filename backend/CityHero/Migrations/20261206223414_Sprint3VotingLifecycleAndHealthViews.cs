using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace CityHero.Migrations
{
    /// <inheritdoc />
    public partial class Sprint3VotingLifecycleAndHealthViews : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("""
                CREATE OR ALTER TRIGGER trActions_Check ON Actions
                AFTER INSERT
                AS
                BEGIN
                    SET NOCOUNT ON;
                    DECLARE @Id bigint, @UserId int, @ReportId int, @Type varchar(15), @NewStatus varchar(15);
                    DECLARE @Role varchar(20), @OldStatus varchar(15), @AuthorId int, @Count int;

                    IF (SELECT COUNT(*) FROM inserted) > 1
                        THROW 50010, 'Insert one action at a time.', 1;

                    SELECT @Id = Id, @UserId = UserId, @ReportId = ReportId, @Type = Type, @NewStatus = NewStatus
                    FROM inserted;

                    SELECT @Role = RoleCode FROM Users WHERE Id = @UserId;

                    IF (@Type IN ('Create', 'Confirm', 'Deny', 'Contest') AND @Role <> 'Citizen')
                       OR (@Type = 'StatusChange' AND @Role <> 'Authority')
                       OR (@Type IN ('Delete', 'Reopen', 'Uphold') AND @Role <> 'Admin')
                        THROW 50011, 'Your role cannot perform this action.', 1;

                    IF @Role = 'Authority'
                       AND NOT EXISTS (SELECT 1 FROM InstitutionMembers WHERE UserId = @UserId AND ApprovedAt IS NOT NULL)
                        THROW 50012, 'The institution account is not approved yet.', 1;

                    SELECT TOP 1 @OldStatus = CASE Type
                                                  WHEN 'Create' THEN 'Registered'
                                                  WHEN 'Delete' THEN 'Deleted'
                                                  WHEN 'Reopen' THEN 'InReview'
                                                  ELSE NewStatus
                                              END
                    FROM Actions
                    WHERE ReportId = @ReportId AND Id < @Id
                      AND Type IN ('Create', 'StatusChange', 'Delete', 'Reopen')
                    ORDER BY Id DESC;

                    IF @Type <> 'Create' AND @OldStatus IS NULL
                        THROW 50014, 'The report does not exist.', 1;

                    IF @Type IN ('Confirm', 'Deny') AND @OldStatus NOT IN ('Registered', 'InReview', 'InProgress')
                        THROW 50015, 'Only open reports can be confirmed or denied.', 1;

                    IF @Type = 'StatusChange'
                       AND NOT ((@OldStatus = 'Registered' AND @NewStatus = 'InReview')
                             OR (@OldStatus = 'InReview'   AND @NewStatus IN ('InProgress', 'Rejected', 'Duplicate'))
                             OR (@OldStatus = 'InProgress' AND @NewStatus = 'Resolved'))
                        THROW 50016, 'This status change is not allowed.', 1;

                    SELECT @AuthorId = UserId FROM Actions WHERE ReportId = @ReportId AND Type = 'Create';

                    IF @Type IN ('Confirm', 'Deny') AND @AuthorId = @UserId
                        THROW 50017, 'You cannot vote on your own report.', 1;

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
                CREATE OR ALTER VIEW vReportDetails AS
                SELECT x.*,
                       GREATEST(0, x.Severity * 10 + (x.Confirmations - x.Denials) * 5) AS HeatScore
                FROM (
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
                           s.StatusDate,
                           (SELECT COUNT(*) FROM Actions v WHERE v.ReportId = r.Id AND v.Type = 'Confirm') AS Confirmations,
                           (SELECT COUNT(*) FROM Actions v WHERE v.ReportId = r.Id AND v.Type = 'Deny') AS Denials
                    FROM Reports r
                    JOIN Categories c ON c.Id = r.CategoryId
                    JOIN Actions cr ON cr.ReportId = r.Id AND cr.Type = 'Create'
                    JOIN vReportStatus s ON s.ReportId = r.Id
                ) x;
                """);

            migrationBuilder.Sql("""
                CREATE VIEW vReportHistory AS
                SELECT a.Id,
                       a.ReportId,
                       a.Type,
                       CASE a.Type
                            WHEN 'Create' THEN 'Registered'
                            WHEN 'Delete' THEN 'Deleted'
                            WHEN 'Reopen' THEN 'InReview'
                            ELSE a.NewStatus
                       END AS Status,
                       a.Note,
                       a.CreatedAt,
                       i.Name AS InstitutionName
                FROM Actions a
                LEFT JOIN InstitutionMembers m ON m.UserId = a.UserId
                LEFT JOIN Institutions i ON i.Id = m.InstitutionId
                WHERE a.Type IN ('Create', 'StatusChange', 'Delete', 'Reopen', 'Uphold');
                """);

            migrationBuilder.Sql("""
                CREATE OR ALTER VIEW vUserScores AS
                SELECT x.UserId,
                       x.CreatedReports,
                       x.Votes,
                       x.ResolvedReports,
                       x.CreatedReports * 10 + x.Votes * 2 + x.ResolvedReports * 20 AS Xp,
                       (x.CreatedReports * 10 + x.Votes * 2 + x.ResolvedReports * 20) / 100 + 1 AS Level
                FROM (
                    SELECT u.Id AS UserId,
                           (SELECT COUNT(*) FROM vReportDetails d
                            WHERE d.AuthorId = u.Id AND d.Status NOT IN ('Deleted', 'Rejected', 'Duplicate')) AS CreatedReports,
                           (SELECT COUNT(*) FROM Actions a
                            WHERE a.UserId = u.Id AND a.Type IN ('Confirm', 'Deny')) AS Votes,
                           (SELECT COUNT(*) FROM vReportDetails d
                            WHERE d.AuthorId = u.Id AND d.Status = 'Resolved') AS ResolvedReports
                    FROM Users u
                    WHERE u.RoleCode = 'Citizen'
                ) x;
                """);

            migrationBuilder.Sql("""
                CREATE VIEW vCityHealth AS
                SELECT x.CityHealth,
                       CASE WHEN x.CityHealth < 40 THEN 'Degraded'
                            WHEN x.CityHealth < 70 THEN 'Renovation'
                            ELSE 'Green'
                       END AS Tier
                FROM (
                    SELECT CASE WHEN COUNT(*) = 0 THEN 100
                                ELSE 100 * SUM(CASE WHEN Status = 'Resolved' THEN 1 ELSE 0 END) / COUNT(*)
                           END AS CityHealth
                    FROM vReportDetails
                    WHERE CreatedAt >= DATEADD(day, -30, GETDATE())
                      AND Status NOT IN ('Deleted', 'Rejected', 'Duplicate')
                ) x;
                """);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("""
                DROP VIEW IF EXISTS vCityHealth;
                DROP VIEW IF EXISTS vReportHistory;
                """);

            migrationBuilder.Sql("""
                CREATE OR ALTER VIEW vReportDetails AS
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
                CREATE OR ALTER VIEW vUserScores AS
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
                CREATE OR ALTER TRIGGER trActions_Check ON Actions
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
        }
    }
}
