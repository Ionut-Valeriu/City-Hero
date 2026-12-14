using System;
using CityHero.Data;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace CityHero.Migrations
{
    /// <inheritdoc />
    public partial class AuthorityCoverageZonesAndEmailFallback : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "CoverageZones",
                columns: table => new
                {
                    Id = table.Column<int>(type: "int", nullable: false)
                        .Annotation("SqlServer:Identity", "1, 1"),
                    Code = table.Column<string>(type: "varchar(30)", nullable: false),
                    Name = table.Column<string>(type: "nvarchar(100)", nullable: false),
                    City = table.Column<string>(type: "nvarchar(60)", nullable: false),
                    IsCityWide = table.Column<bool>(type: "bit", nullable: false),
                    PolygonJson = table.Column<string>(type: "nvarchar(max)", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_CoverageZones", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "InstitutionCategories",
                columns: table => new
                {
                    InstitutionId = table.Column<int>(type: "int", nullable: false),
                    CategoryId = table.Column<int>(type: "int", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_InstitutionCategories", x => new { x.InstitutionId, x.CategoryId });
                    table.ForeignKey(
                        name: "FK_InstitutionCategories_Categories_CategoryId",
                        column: x => x.CategoryId,
                        principalTable: "Categories",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "FK_InstitutionCategories_Institutions_InstitutionId",
                        column: x => x.InstitutionId,
                        principalTable: "Institutions",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "ReportEmailDispatches",
                columns: table => new
                {
                    Id = table.Column<int>(type: "int", nullable: false)
                        .Annotation("SqlServer:Identity", "1, 1"),
                    ReportId = table.Column<int>(type: "int", nullable: false),
                    ZoneName = table.Column<string>(type: "nvarchar(100)", nullable: false),
                    RecipientInstitution = table.Column<string>(type: "nvarchar(150)", nullable: false),
                    RecipientEmail = table.Column<string>(type: "nvarchar(150)", nullable: false),
                    Status = table.Column<string>(type: "varchar(20)", nullable: false),
                    SentAt = table.Column<DateTime>(type: "datetime2", nullable: false, defaultValueSql: "GETUTCDATE()"),
                    ErrorMessage = table.Column<string>(type: "nvarchar(300)", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_ReportEmailDispatches", x => x.Id);
                    table.ForeignKey(
                        name: "FK_ReportEmailDispatches_Reports_ReportId",
                        column: x => x.ReportId,
                        principalTable: "Reports",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "ExternalAuthorityContacts",
                columns: table => new
                {
                    Id = table.Column<int>(type: "int", nullable: false)
                        .Annotation("SqlServer:Identity", "1, 1"),
                    ZoneId = table.Column<int>(type: "int", nullable: false),
                    CategoryId = table.Column<int>(type: "int", nullable: true),
                    InstitutionName = table.Column<string>(type: "nvarchar(150)", nullable: false),
                    Email = table.Column<string>(type: "nvarchar(150)", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_ExternalAuthorityContacts", x => x.Id);
                    table.ForeignKey(
                        name: "FK_ExternalAuthorityContacts_Categories_CategoryId",
                        column: x => x.CategoryId,
                        principalTable: "Categories",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.SetNull);
                    table.ForeignKey(
                        name: "FK_ExternalAuthorityContacts_CoverageZones_ZoneId",
                        column: x => x.ZoneId,
                        principalTable: "CoverageZones",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "InstitutionZones",
                columns: table => new
                {
                    InstitutionId = table.Column<int>(type: "int", nullable: false),
                    ZoneId = table.Column<int>(type: "int", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_InstitutionZones", x => new { x.InstitutionId, x.ZoneId });
                    table.ForeignKey(
                        name: "FK_InstitutionZones_CoverageZones_ZoneId",
                        column: x => x.ZoneId,
                        principalTable: "CoverageZones",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "FK_InstitutionZones_Institutions_InstitutionId",
                        column: x => x.InstitutionId,
                        principalTable: "Institutions",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "UQ_CoverageZones_Code",
                table: "CoverageZones",
                column: "Code",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_ExternalAuthorityContacts_CategoryId",
                table: "ExternalAuthorityContacts",
                column: "CategoryId");

            migrationBuilder.CreateIndex(
                name: "IX_ExternalAuthorityContacts_ZoneId",
                table: "ExternalAuthorityContacts",
                column: "ZoneId");

            migrationBuilder.CreateIndex(
                name: "IX_InstitutionCategories_CategoryId",
                table: "InstitutionCategories",
                column: "CategoryId");

            migrationBuilder.CreateIndex(
                name: "IX_InstitutionZones_ZoneId",
                table: "InstitutionZones",
                column: "ZoneId");

            migrationBuilder.CreateIndex(
                name: "UQ_ReportEmailDispatches_Report_Email",
                table: "ReportEmailDispatches",
                columns: new[] { "ReportId", "RecipientEmail" },
                unique: true);

            migrationBuilder.Sql($"""
                INSERT INTO CoverageZones (Code, Name, City, IsCityWide, PolygonJson) VALUES
                    ('BUC_ALL', N'București — Tot orașul', N'București', 1, N'{BucharestCoverageData.CityWidePolygonJson}'),
                    ('BUC_S1', N'Sector 1', N'București', 0, N'{BucharestCoverageData.Sector1PolygonJson}'),
                    ('BUC_S2', N'Sector 2', N'București', 0, N'{BucharestCoverageData.Sector2PolygonJson}'),
                    ('BUC_S3', N'Sector 3', N'București', 0, N'{BucharestCoverageData.Sector3PolygonJson}'),
                    ('BUC_S4', N'Sector 4', N'București', 0, N'{BucharestCoverageData.Sector4PolygonJson}'),
                    ('BUC_S5', N'Sector 5', N'București', 0, N'{BucharestCoverageData.Sector5PolygonJson}'),
                    ('BUC_S6', N'Sector 6', N'București', 0, N'{BucharestCoverageData.Sector6PolygonJson}');

                DECLARE @ZAll int = (SELECT Id FROM CoverageZones WHERE Code = 'BUC_ALL');
                DECLARE @ZS1 int = (SELECT Id FROM CoverageZones WHERE Code = 'BUC_S1');
                DECLARE @ZS2 int = (SELECT Id FROM CoverageZones WHERE Code = 'BUC_S2');
                DECLARE @ZS3 int = (SELECT Id FROM CoverageZones WHERE Code = 'BUC_S3');
                DECLARE @ZS4 int = (SELECT Id FROM CoverageZones WHERE Code = 'BUC_S4');
                DECLARE @ZS5 int = (SELECT Id FROM CoverageZones WHERE Code = 'BUC_S5');
                DECLARE @ZS6 int = (SELECT Id FROM CoverageZones WHERE Code = 'BUC_S6');

                DECLARE @CatWater int = (SELECT Id FROM Categories WHERE Name = N'Rețele de apă / Canalizare');
                DECLARE @CatSignals int = (SELECT Id FROM Categories WHERE Name = N'Semnalizare rutieră');

                INSERT INTO ExternalAuthorityContacts (ZoneId, CategoryId, InstitutionName, Email) VALUES
                    (@ZS1, NULL, N'Primăria Sectorului 1 București', N'sesizari@primariasector1.ro'),
                    (@ZS2, NULL, N'Primăria Sectorului 2 București', N'sesizari@ps2.ro'),
                    (@ZS3, NULL, N'Primăria Sectorului 3 București', N'sesizari@primarie3.ro'),
                    (@ZS4, NULL, N'Primăria Sectorului 4 București', N'sesizari@ps4.ro'),
                    (@ZS5, NULL, N'Primăria Sectorului 5 București', N'sesizari@sector5.ro'),
                    (@ZS6, NULL, N'Primăria Sectorului 6 București', N'sesizari@primarie6.ro'),
                    (@ZAll, NULL, N'Primăria Municipiului București', N'relatiipublice@pmb.ro');

                IF @CatWater IS NOT NULL
                    INSERT INTO ExternalAuthorityContacts (ZoneId, CategoryId, InstitutionName, Email)
                    VALUES (@ZAll, @CatWater, N'Apa Nova București', N'sesizari@apanovabucuresti.ro');

                IF @CatSignals IS NOT NULL
                    INSERT INTO ExternalAuthorityContacts (ZoneId, CategoryId, InstitutionName, Email)
                    VALUES (@ZAll, @CatSignals, N'Administrația Străzilor București', N'dispecerat@aspmb.ro');
                """);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "ExternalAuthorityContacts");

            migrationBuilder.DropTable(
                name: "InstitutionCategories");

            migrationBuilder.DropTable(
                name: "InstitutionZones");

            migrationBuilder.DropTable(
                name: "ReportEmailDispatches");

            migrationBuilder.DropTable(
                name: "CoverageZones");
        }
    }
}
