using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace CityHero.Migrations
{
    /// <inheritdoc />
    public partial class Sprint1ProceduresTriggersAndSeed : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("""
                CREATE TRIGGER trUsers_RoleChange ON Users
                AFTER UPDATE
                AS
                BEGIN
                    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.Id = i.Id
                               WHERE i.RoleCode <> d.RoleCode)
                        THROW 50001, 'The role of an account cannot be changed.', 1;
                END;
                """);

            migrationBuilder.Sql("""
                CREATE TRIGGER trInstitutionMembers_Role ON InstitutionMembers
                AFTER INSERT, UPDATE
                AS
                BEGIN
                    IF EXISTS (SELECT 1 FROM inserted i JOIN Users u ON u.Id = i.UserId
                               WHERE u.RoleCode <> 'Authority')
                        THROW 50002, 'Only Authority accounts can belong to an institution.', 1;
                END;
                """);

            migrationBuilder.Sql("""
                CREATE PROCEDURE usp_RegisterAuthority
                    @FullName        nvarchar(100),
                    @Email           nvarchar(100),
                    @PasswordHash    nvarchar(256),
                    @InstitutionName nvarchar(150),
                    @FiscalCode      varchar(10),
                    @UserId          int OUTPUT
                AS
                BEGIN
                    SET NOCOUNT ON;
                    DECLARE @InstitutionId int;

                    BEGIN TRY
                        BEGIN TRANSACTION;

                        SELECT @InstitutionId = Id FROM Institutions WHERE FiscalCode = @FiscalCode;

                        IF @InstitutionId IS NULL
                        BEGIN
                            INSERT INTO Institutions (Name, FiscalCode) VALUES (@InstitutionName, @FiscalCode);
                            SET @InstitutionId = SCOPE_IDENTITY();
                        END

                        INSERT INTO Users (RoleCode, FullName, Email, PasswordHash)
                        VALUES ('Authority', @FullName, @Email, @PasswordHash);

                        SET @UserId = SCOPE_IDENTITY();

                        INSERT INTO InstitutionMembers (UserId, InstitutionId) VALUES (@UserId, @InstitutionId);

                        COMMIT;
                    END TRY
                    BEGIN CATCH
                        IF @@TRANCOUNT > 0 ROLLBACK;
                        THROW;
                    END CATCH
                END;
                """);

            migrationBuilder.Sql("""
                INSERT INTO Roles (Code, Name) VALUES
                    ('Citizen', N'Cetățean'),
                    ('Authority', N'Autoritate'),
                    ('Admin', N'Administrator');

                INSERT INTO Categories (Name) VALUES
                    (N'Străzi / Alei / Trotuare / Poduri'),
                    (N'Iluminat public'),
                    (N'Salubritate'),
                    (N'Depozitări ilegale de deșeuri'),
                    (N'Spații verzi / Parcuri'),
                    (N'Mobilier urban'),
                    (N'Semnalizare rutieră'),
                    (N'Parcări neregulamentare'),
                    (N'Piste de biciclete'),
                    (N'Rețele de apă / Canalizare'),
                    (N'Lucrări / Șantiere nesemnalizate'),
                    (N'Pericol temporar'),
                    (N'Altele');

                INSERT INTO Users (RoleCode, FullName, Email, PasswordHash) VALUES
                    ('Admin', N'Administrator', N'admin@cityhero.ro',
                     N'AQAAAAIAAYagAAAAEI2uy0dGhV4pbZMcgfRqsjOuYbDgKS3T6EXGKjEyOyp32X+fqeQCEdrITGumE9vw4g==');
                """);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("""
                DELETE FROM Users WHERE Email = N'admin@cityhero.ro';
                DELETE FROM Categories WHERE Name IN (
                    N'Străzi / Alei / Trotuare / Poduri',
                    N'Iluminat public',
                    N'Salubritate',
                    N'Depozitări ilegale de deșeuri',
                    N'Spații verzi / Parcuri',
                    N'Mobilier urban',
                    N'Semnalizare rutieră',
                    N'Parcări neregulamentare',
                    N'Piste de biciclete',
                    N'Rețele de apă / Canalizare',
                    N'Lucrări / Șantiere nesemnalizate',
                    N'Pericol temporar',
                    N'Altele'
                );
                DELETE FROM Roles WHERE Code IN ('Citizen', 'Authority', 'Admin');
                """);

            migrationBuilder.Sql("DROP PROCEDURE IF EXISTS usp_RegisterAuthority;");
            migrationBuilder.Sql("DROP TRIGGER IF EXISTS trInstitutionMembers_Role;");
            migrationBuilder.Sql("DROP TRIGGER IF EXISTS trUsers_RoleChange;");
        }
    }
}
