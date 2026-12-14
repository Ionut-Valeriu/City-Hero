# CityHero Containerized Staging & Production Deployment (`compose.prod.yaml`)

Runs the 3-tier **CityHero** stack in three containers over an isolated internal network (`cityhero-net`):

- **`cityhero-api`** (`:8080` exposed) — ASP.NET Core 10 REST API + compiled Flutter Web client (`wwwroot/`), mounting persistent volume `photos` at `/app/photos`, with liveness (`/health`) and SQL readiness (`/health/ready`) endpoints.
- **`cityhero-db`** (`:1433` internal only, **not exposed externally**) — SQL Server 2022, mounting persistent volume `sql-data` at `/var/opt/mssql`.
- **`cityhero-mail`** (`:8025` web inbox UI, SMTP `:1025` internal) — Mailpit SMTP test inbox capturing automatic email-fallback dispatches for sectors/categories without an active authority account (open `http://localhost:8025` to inspect sent notifications live).

---

## 1. Linux VM Staging / Local Deployment (Docker Compose or Podman Compose)

1. Create a local gitignored `.env` from `.env.example` and configure strong secrets (never commit real passwords):
   ```bash
   cp .env.example .env
   ```
   Required variables in `.env`:
   - `DB_PASSWORD` — SQL Server `sa` password (min 8 chars, upper + lower + digit + symbol)
   - `JWT_KEY` — random HS256 signing secret (min 32 chars)
   - Optional for staging/EPIC 1 demo:
     - `ADMIN_SEED_PASSWORD` — sets the `admin@cityhero.ro` password hash on startup
     - `SEED_EPIC1_DEMO=true` + `DEMO_SEED_PASSWORD` — loads Bucharest EPIC 1 demo data through the real SQL stored procedures and triggers without duplicating records on restart (keep `false` in production)

2. Build and start the containerized stack:
   ```bash
   docker compose -f compose.prod.yaml up -d --build
   # or with Podman:
   # podman compose -f compose.prod.yaml up -d --build
   ```

3. Verify container health and network isolation (`1433` must NOT be published on the host):
   ```bash
   docker compose -f compose.prod.yaml ps
   curl -fsS http://localhost:8080/health
   curl -fsS http://localhost:8080/health/ready
   ```
   Open `http://localhost:8080` (or `http://<vm-ip>:8080`) to access the Flutter Web application.

4. Stop while preserving `sql-data` and `photos` volumes:
   ```bash
   docker compose -f compose.prod.yaml down
   ```

---

## 2. EPIC 1 Demo Seed Fixtures (`SEED_EPIC1_DEMO=true`)

When `SEED_EPIC1_DEMO=true` and `DEMO_SEED_PASSWORD` (≥ 8 chars) are provided in `.env`, `Epic1DemoSeeder` inserts the demo data once via `usp_RegisterAuthority`, `usp_CreateReport`, and the live SQL triggers:

- **Administrator:** `admin@cityhero.ro` *(password from `ADMIN_SEED_PASSWORD`)*
- **Approved Authority (Scenario 1):** `autoritate@pmb.ro` — *Primăria Municipiului București* (CIF `4267117`, scoped to **Sectors 1–5** so **Sector 6** triggers automatic email fallback to `sesizari@primarie6.ro` visible in Mailpit at `http://localhost:8025`)
- **Pending Invalid Request (Scenario 2 — for Admin Reject on `E12`):** `test.nevalid@firma-fictiva.ro` — *Asociația Fictivă Test* (CIF `00000001`)
- **Citizens:**
  - **Citizen A (`88 XP`, Level 1, 5 daily report slots free):** `citizen2@cityhero.ro` (*Andrei Ionescu*) — creating R1 reaches `98 XP` (Level 1), and resolving R1 (`+20 XP`) advances to **Level 2 (`118 XP`)**
  - **Citizen B (5 daily slots free):** `maria.stan@cityhero.ro` (*Maria Stan*) — ready for ~30 m duplicate prompt on R1 and Denial on R2
  - **Citizen C (5 daily slots free):** `dan.popescu@cityhero.ro` (*Dan Popescu*) — ready for `< 10 m` auto-confirm on R1 and Denial on R2
  - **Citizen D (author of unconfirmed R2):** `elena.vasilescu@cityhero.ro` (*Elena Vasilescu*)
  - **Migration citizen:** `citizen@cityhero.ro` (*Ion Popescu*)
- **17 Bucharest reports** (`12` `Resolved` + `5` Open, including unconfirmed `R2` with `0` votes and Heat `30`):
  - Starts at **`70%` (*Green*)** → creating R1 drops City Health to **`66%` (*Renovation*)** → resolving R1 returns it to **`72%` (*Green*)** → rejecting R2 removes it from the denominator (**`76%` *Green***).
  - All open seeded reports stay at Heat Score **`≤ 40`** so R1 (`4×10 + 2×5 = 50`) jumps straight to `#1` in `E9`.

---

## 3. Automated Containerized EPIC 1 E2E Verification (`#58`)

Run the xUnit containerized E2E suite against the live Docker/Podman stack:

```bash
CITYHERO_BASE_URL=http://localhost:8080 \
ADMIN_SEED_PASSWORD='<your-admin-password>' \
  dotnet test backend/CityHero.Tests/CityHero.Tests.csproj \
    --filter FullyQualifiedName~ContainerizedEpic1E2ETests
```

The live E2E test validates:
- `/health`, `/health/ready` (SQL Server connected), and Flutter Web SPA serving (`/` + `/login` fallback + JSON 404 on unknown `/api/*` routes)
- `401` unauthenticated & `403` cross-role RBAC enforcement
- Pending Authority login rejection (`403`) → Admin `E12` approval → Authority login (`200`)
- Live PNG photo upload (`POST /api/photos`) & retrieval from persistent storage
- Citizen A report creation (`+10 XP`) & GDPR anonymity on `GET /api/reports/{id}`
- `<10 m` auto-confirmation (`+2 XP`) & `10–50 m` duplicate warning (`409 DUPLICATE_WARNING`)
- Citizen B confirmation vote (`+2 XP`, Heat Score increase), double-vote (`409`), and self-vote (`409`) blocking
- Authority prioritized Heat Score queue (`E9`), illegal status jump (`400`) & blank note (`400`) rejection, and full `Registered → InReview → InProgress → Resolved` lifecycle (`E11`)
- Citizen A `+20 XP` resolution bonus, full chronological history (`E7`), and `GET /api/cityhealth` percentage/tier update.
