# CityHero Containerized Deployment (`compose.prod.yaml`)

Runs the 3-tier **CityHero** stack in two containers over an isolated internal network (`cityhero-net`):

- **`cityhero-api`** (`:8080` exposed) — ASP.NET Core 10 REST API + compiled Flutter Web client (`wwwroot/`), mounting persistent volume `photos` at `/app/photos`.
- **`cityhero-db`** (`:1433` internal only, **not exposed externally**) — SQL Server 2022, mounting persistent volume `sql-data` at `/var/opt/mssql`.

## Quick Start (Docker Compose or Podman Compose)

1. Create `.env` from `.env.example` and set strong `DB_PASSWORD` and `JWT_KEY` values:
   ```bash
   cp .env.example .env
   ```
2. Build and start the stack:
   ```bash
   docker compose -f compose.prod.yaml up -d --build
   # or with Podman:
   # podman compose -f compose.prod.yaml up -d --build
   ```
3. Verify health & endpoints:
   ```bash
   curl http://localhost:8080/health
   # Open http://localhost:8080 in a browser for the Flutter Web app
   ```
4. Stop (preserving `sql-data` and `photos` volumes):
   ```bash
   docker compose -f compose.prod.yaml down
   ```
