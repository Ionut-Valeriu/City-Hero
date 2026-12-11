using CityHero.Data.Entities;
using CityHero.Data.Views;
using Microsoft.EntityFrameworkCore;

namespace CityHero.Data;

public class CityHeroDbContext(DbContextOptions<CityHeroDbContext> options) : DbContext(options)
{
    public DbSet<Role> Roles => Set<Role>();
    public DbSet<User> Users => Set<User>();
    public DbSet<Institution> Institutions => Set<Institution>();
    public DbSet<InstitutionMember> InstitutionMembers => Set<InstitutionMember>();
    public DbSet<Sanction> Sanctions => Set<Sanction>();
    public DbSet<Category> Categories => Set<Category>();
    public DbSet<Report> Reports => Set<Report>();
    public DbSet<ReportAction> Actions => Set<ReportAction>();

    public DbSet<ReportDetailView> ReportDetails => Set<ReportDetailView>();
    public DbSet<ReportHistoryView> ReportHistory => Set<ReportHistoryView>();
    public DbSet<UserScoreView> UserScores => Set<UserScoreView>();
    public DbSet<CityHealthView> CityHealth => Set<CityHealthView>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);

        modelBuilder.Entity<Role>(entity =>
        {
            entity.ToTable("Roles");
            entity.HasKey(r => r.Code);
            entity.Property(r => r.Code)
                .HasColumnType("varchar(20)")
                .IsRequired();
            entity.Property(r => r.Name)
                .HasColumnType("nvarchar(30)")
                .IsRequired();
        });

        modelBuilder.Entity<User>(entity =>
        {
            entity.ToTable("Users", t =>
            {
                t.HasCheckConstraint("CK_Users_FullName", "LEN(FullName) > 0");
                t.HasCheckConstraint("CK_Users_Email", "Email LIKE '%_@_%._%'");
                t.HasTrigger("trUsers_RoleChange");
            });

            entity.HasKey(u => u.Id);
            entity.Property(u => u.RoleCode)
                .HasColumnType("varchar(20)")
                .IsRequired();
            entity.Property(u => u.FullName)
                .HasColumnType("nvarchar(100)")
                .IsRequired();
            entity.Property(u => u.Email)
                .HasColumnType("nvarchar(100)")
                .IsRequired();
            entity.Property(u => u.PasswordHash)
                .HasColumnType("nvarchar(256)")
                .IsRequired();
            entity.Property(u => u.CreatedAt)
                .HasColumnType("datetime2")
                .HasDefaultValueSql("GETDATE()")
                .ValueGeneratedOnAdd();

            entity.HasIndex(u => u.Email)
                .IsUnique()
                .HasDatabaseName("UQ_Users_Email");

            entity.HasOne(u => u.Role)
                .WithMany(r => r.Users)
                .HasForeignKey(u => u.RoleCode)
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<Institution>(entity =>
        {
            entity.ToTable("Institutions", t =>
            {
                t.HasCheckConstraint("CK_Institutions_Name", "LEN(Name) > 0");
                t.HasCheckConstraint("CK_Institutions_CIF", "FiscalCode NOT LIKE '%[^0-9]%' AND LEN(FiscalCode) >= 2");
            });

            entity.HasKey(i => i.Id);
            entity.Property(i => i.Name)
                .HasColumnType("nvarchar(150)")
                .IsRequired();
            entity.Property(i => i.FiscalCode)
                .HasColumnType("varchar(10)")
                .IsRequired();

            entity.HasIndex(i => i.FiscalCode)
                .IsUnique()
                .HasDatabaseName("UQ_Institutions_FiscalCode");
        });

        modelBuilder.Entity<InstitutionMember>(entity =>
        {
            entity.ToTable("InstitutionMembers", t =>
            {
                t.HasTrigger("trInstitutionMembers_Role");
            });

            entity.HasKey(m => m.UserId);
            entity.Property(m => m.ApprovedAt)
                .HasColumnType("datetime2");

            entity.HasOne(m => m.User)
                .WithOne(u => u.InstitutionMember)
                .HasForeignKey<InstitutionMember>(m => m.UserId)
                .OnDelete(DeleteBehavior.Restrict);

            entity.HasOne(m => m.Institution)
                .WithMany(i => i.Members)
                .HasForeignKey(m => m.InstitutionId)
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<Sanction>(entity =>
        {
            entity.ToTable("Sanctions", t =>
            {
                t.HasCheckConstraint("CK_Sanctions_Reason", "LEN(Reason) > 0");
                t.HasCheckConstraint("CK_Sanctions_Dates", "EndsAt IS NULL OR EndsAt > StartsAt");
                t.HasTrigger("trSanctions_Check");
            });

            entity.HasKey(s => s.Id);
            entity.Property(s => s.Reason)
                .HasColumnType("nvarchar(300)")
                .IsRequired();
            entity.Property(s => s.StartsAt)
                .HasColumnType("datetime2")
                .HasDefaultValueSql("GETDATE()")
                .ValueGeneratedOnAdd();
            entity.Property(s => s.EndsAt)
                .HasColumnType("datetime2");

            entity.HasOne(s => s.User)
                .WithMany(u => u.Sanctions)
                .HasForeignKey(s => s.UserId)
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<Category>(entity =>
        {
            entity.ToTable("Categories", t =>
            {
                t.HasCheckConstraint("CK_Categories_Name", "LEN(Name) > 0");
            });

            entity.HasKey(c => c.Id);
            entity.Property(c => c.Name)
                .HasColumnType("nvarchar(50)")
                .IsRequired();

            entity.HasIndex(c => c.Name)
                .IsUnique()
                .HasDatabaseName("UQ_Categories_Name");
        });

        modelBuilder.Entity<Report>(entity =>
        {
            entity.ToTable("Reports", t =>
            {
                t.HasCheckConstraint("CK_Reports_Description", "LEN(Description) BETWEEN 10 AND 500");
                t.HasCheckConstraint("CK_Reports_Severity", "Severity BETWEEN 1 AND 5");
                t.HasCheckConstraint("CK_Reports_Coords", "Latitude BETWEEN -90 AND 90 AND Longitude BETWEEN -180 AND 180");
                t.HasTrigger("trReports_NoChange");
            });

            entity.HasKey(r => r.Id);
            entity.Property(r => r.Description)
                .HasColumnType("nvarchar(500)")
                .IsRequired();
            entity.Property(r => r.Severity)
                .HasColumnType("tinyint")
                .IsRequired();
            entity.Property(r => r.Latitude)
                .HasColumnType("decimal(9,6)")
                .IsRequired();
            entity.Property(r => r.Longitude)
                .HasColumnType("decimal(9,6)")
                .IsRequired();
            entity.Property(r => r.PhotoPath)
                .HasColumnType("nvarchar(255)");

            entity.HasIndex(r => r.PhotoPath)
                .IsUnique()
                .HasDatabaseName("UX_Reports_PhotoPath")
                .HasFilter("[PhotoPath] IS NOT NULL");

            entity.HasOne(r => r.Category)
                .WithMany(c => c.Reports)
                .HasForeignKey(r => r.CategoryId)
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<ReportAction>(entity =>
        {
            entity.ToTable("Actions", t =>
            {
                t.HasCheckConstraint(
                    "CK_Actions_Type",
                    "Type IN ('Create', 'Confirm', 'Deny', 'Contest', 'StatusChange', 'Delete', 'Reopen', 'Uphold')");
                t.HasCheckConstraint(
                    "CK_Actions_NewStatus",
                    "(Type = 'StatusChange' AND NewStatus IS NOT NULL AND NewStatus IN ('InReview', 'InProgress', 'Resolved', 'Rejected', 'Duplicate')) OR (Type <> 'StatusChange' AND NewStatus IS NULL)");
                t.HasCheckConstraint(
                    "CK_Actions_Note",
                    "(Type IN ('StatusChange', 'Delete', 'Reopen', 'Uphold') AND Note IS NOT NULL AND LEN(Note) > 0) OR (Type IN ('Create', 'Confirm', 'Deny', 'Contest') AND Note IS NULL)");
                t.HasTrigger("trActions_NoChange");
                t.HasTrigger("trActions_Check");
            });

            entity.HasKey(a => a.Id);
            entity.Property(a => a.Type)
                .HasColumnType("varchar(15)")
                .IsRequired();
            entity.Property(a => a.NewStatus)
                .HasColumnType("varchar(15)");
            entity.Property(a => a.Note)
                .HasColumnType("nvarchar(500)");
            entity.Property(a => a.CreatedAt)
                .HasColumnType("datetime2")
                .HasDefaultValueSql("GETDATE()")
                .ValueGeneratedOnAdd();

            entity.HasIndex(a => a.ReportId, "UX_Actions_Create")
                .IsUnique()
                .HasFilter("[Type] = 'Create'");

            entity.HasIndex(a => new { a.ReportId, a.UserId }, "UX_Actions_Vote")
                .IsUnique()
                .HasFilter("[Type] IN ('Confirm', 'Deny')");

            entity.HasIndex(a => new { a.ReportId, a.UserId }, "UX_Actions_Contest")
                .IsUnique()
                .HasFilter("[Type] = 'Contest'");

            entity.HasIndex(a => a.ReportId, "UX_Actions_Delete")
                .IsUnique()
                .HasFilter("[Type] = 'Delete'");

            entity.HasIndex(a => a.ReportId, "UX_Actions_Reopen")
                .IsUnique()
                .HasFilter("[Type] = 'Reopen'");

            entity.HasIndex(a => a.ReportId, "IX_Actions_ReportId");

            entity.HasIndex(a => a.UserId, "IX_Actions_UserId");

            entity.HasOne(a => a.User)
                .WithMany(u => u.Actions)
                .HasForeignKey(a => a.UserId)
                .OnDelete(DeleteBehavior.Restrict);

            entity.HasOne(a => a.Report)
                .WithMany(r => r.Actions)
                .HasForeignKey(a => a.ReportId)
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<ReportDetailView>(entity =>
        {
            entity.HasNoKey();
            entity.ToView("vReportDetails");
            entity.Property(v => v.Latitude).HasColumnType("decimal(9,6)");
            entity.Property(v => v.Longitude).HasColumnType("decimal(9,6)");
        });

        modelBuilder.Entity<UserScoreView>(entity =>
        {
            entity.HasNoKey();
            entity.ToView("vUserScores");
        });

        modelBuilder.Entity<ReportHistoryView>(entity =>
        {
            entity.HasNoKey();
            entity.ToView("vReportHistory");
        });

        modelBuilder.Entity<CityHealthView>(entity =>
        {
            entity.HasNoKey();
            entity.ToView("vCityHealth");
        });
    }
}
