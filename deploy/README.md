# CityHero Containerized Staging & Production Deployment (`compose.prod.yaml`)

Runs the 3-tier **CityHero** stack in two containers over an isolated internal network (`cityhero-net`):

- **`cityhero-api`** (`:8080` exposed) — ASP.NET Core 10 REST API + compiled Flutter Web client (`wwwroot/`), mounting persistent volume `photos` at `/app/photos`, with liveness (`/health`) and SQL readiness (`/health/ready`) endpoints.
- **`cityhero-db`** (`:1433` internal only, **not exposed externally**) — SQL Server 2022, mounting persistent volume `sql-data` at `/var/opt/mssql`.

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
- **Approved Authority:** `autoritate@pmb.ro` — *Primăria Municipiului București* (CIF `4267117`)
- **Pending Authorities (for live `E12` Approve/Reject demo):**
  - `dispecerat@asb.ro` — *Administrația Străzilor București* (CIF `4433953`)
  - `office@alpab.ro` — *Administrația Lacuri, Parcuri și Agrement București* (CIF `14008314`)
- **Citizens:** `citizen@cityhero.ro` (initial migration citizen), `citizen2@cityhero.ro` (`88 XP`, Level 1 — crosses Level 2 upon creating & resolving a demo report), `maria.stan@cityhero.ro`, `elena.vasilescu@cityhero.ro`
- **17 Bucharest reports** spanning `Registered` (3), `InReview` (1), `InProgress` (1), and `Resolved` (12) — all open reports have Heat Score `≤ 40` so a new demo report with severity `4` and `2` confirmations (Heat `50`) rises straight to `#1` in `E9`, while **City Health** transitions from `66%` (*Renovation*) to `72%` (*Green*) upon resolution.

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
