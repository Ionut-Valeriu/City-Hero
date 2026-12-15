# CityHero REST API Contract

Canonical contract shared between the ASP.NET Core backend (`backend/CityHero`) and the Flutter client (`frontend`).

## Conventions

- **Base URL (dev)**: `http://localhost:8080`
- **Content-Type**: `application/json; charset=utf-8`
- **Authentication**: `Authorization: Bearer <jwt>`
- **JWT Claims**:
  - `sub` (`ClaimTypes.NameIdentifier`): integer `UserId`
  - `email`: user email
  - `name`: user full name
  - `role` (`ClaimTypes.Role`): `Citizen` | `Authority` | `Admin`
  - `exp`: UTC expiration timestamp

## Standard Error Response

All `4xx` / `5xx` API errors return a consistent JSON envelope:

```json
{
  "code": "VALIDATION_ERROR",
  "message": "Datele introduse nu sunt valide.",
  "errors": {
    "email": ["Adresa de email nu este validă."]
  }
}
```

### Standard Error Codes

| HTTP Status | `code` | Meaning |
| :--- | :--- | :--- |
| `400` | `VALIDATION_ERROR` | Invalid field values (bad email, password < 8 chars, non-numeric CIF, missing required fields) |
| `401` | `INVALID_CREDENTIALS` | Wrong email or password |
| `401` | `UNAUTHORIZED` | Missing or invalid/expired JWT |
| `403` | `INSTITUTION_NOT_APPROVED` | Authority account has `ApprovedAt IS NULL` (awaiting Admin approval) |
| `403` | `FORBIDDEN` | Authenticated user's role is not allowed on this endpoint |
| `404` | `NOT_FOUND` | Requested entity does not exist |
| `409` | `EMAIL_ALREADY_EXISTS` | Email is already registered |
| `409` | `ALREADY_APPROVED` | Cannot reject an institutional account that is already approved |
| `500` | `INTERNAL_ERROR` | Unexpected server error |

---

## Sprint 1 Endpoints

### 1. `POST /api/auth/register` (`AllowAnonymous`)

Registers a new `Citizen` or `Authority` account (`Admin` self-registration is forbidden).

#### Request Body
```json
{
  "accountType": "Citizen",
  "fullName": "Ion Popescu",
  "email": "ion.popescu@example.com",
  "password": "Password123!",
  "institutionName": null,
  "fiscalCode": null
}
```
For `"accountType": "Authority"`, `institutionName` (non-empty, ≤150 chars) and `fiscalCode` (numeric only, 2–10 digits) are required.

#### Responses
- **`201 Created` (Citizen)** — auto-logged in:
  ```json
  {
    "pendingApproval": false,
    "token": "<jwt>",
    "expiresAt": "2026-12-03T15:00:00Z",
    "user": {
      "id": 2,
      "role": "Citizen",
      "fullName": "Ion Popescu",
      "email": "ion.popescu@example.com",
      "institutionName": null
    }
  }
  ```
- **`201 Created` (Authority)** — awaits Admin approval (no token issued):
  ```json
  {
    "pendingApproval": true,
    "token": null,
    "expiresAt": null,
    "user": {
      "id": 3,
      "role": "Authority",
      "fullName": "Maria Ionescu",
      "email": "maria@primaria.ro",
      "institutionName": "Primăria Sector 1"
    }
  }
  ```
- **`400 Bad Request`**: `VALIDATION_ERROR`
- **`409 Conflict`**: `EMAIL_ALREADY_EXISTS`

---

### 2. `POST /api/auth/login` (`AllowAnonymous`)

Authenticates any role (`Citizen`, `Authority`, `Admin`). Unapproved `Authority` accounts (`ApprovedAt IS NULL`) are rejected with `403`.

#### Request Body
```json
{
  "email": "ion.popescu@example.com",
  "password": "Password123!"
}
```

#### Responses
- **`200 OK`**:
  ```json
  {
    "pendingApproval": false,
    "token": "<jwt>",
    "expiresAt": "2026-12-03T15:00:00Z",
    "user": {
      "id": 2,
      "role": "Citizen",
      "fullName": "Ion Popescu",
      "email": "ion.popescu@example.com",
      "institutionName": null
    }
  }
  ```
- **`401 Unauthorized`**: `INVALID_CREDENTIALS`
- **`403 Forbidden`**: `INSTITUTION_NOT_APPROVED`

---

### 3. `GET /api/admin/members` (`Authorize(Roles = "Admin")`)

Lists institutional (`Authority`) accounts for screen `E12`.

- **Query parameter**: `status` = `pending` | `approved` | `all` (default: `all`).

#### Response (`200 OK`)
```json
[
  {
    "userId": 3,
    "fullName": "Maria Ionescu",
    "email": "maria@primaria.ro",
    "institutionId": 1,
    "institutionName": "Primăria Sector 1",
    "fiscalCode": "4505359",
    "createdAt": "2026-12-02T15:00:00Z",
    "approvedAt": null
  }
]
```

---

### 4. `PUT /api/admin/members/{userId}` (`Authorize(Roles = "Admin")`)

Approves or rejects a pending institutional account (`E12`).

#### Request Body
```json
{
  "approved": true
}
```

#### Behavior
- `approved: true`: sets `InstitutionMembers.ApprovedAt = DateTime.UtcNow` and returns **`200 OK`** with the updated `InstitutionMemberDto`.
- `approved: false`: allowed only while `ApprovedAt IS NULL`; deletes the pending `InstitutionMembers` and `Users` rows atomically and returns **`204 No Content`**.
- **`404 Not Found`**: `NOT_FOUND` (no institutional member for `userId`).
- **`409 Conflict`**: `ALREADY_APPROVED` (attempting to reject an already-approved account).

---

## Sprint 2 Endpoints — Report Photos

### 5. `POST /api/photos` (`Authorize(Roles = "Citizen")`)

Uploads and validates a report photo (`JPG`/`PNG`, max `5 MB`), persists it on the configured disk volume (`PhotoStorage:RootPath` / `PHOTOS_PATH`), and returns a unique `photoPath` ready to store in `Reports.PhotoPath`.

- **Content-Type**: `multipart/form-data`
- **Form field**: `file` (JPG or PNG, $\le 5\text{ MB}$, validated by extension, content type, and magic bytes)

#### Responses
- **`201 Created`** (`Location: /api/photos/<fileName>`):
  ```json
  {
    "fileName": "9c3a7d8b5c2f4f2ea7f4a6b54f74a3a1.jpg",
    "photoPath": "/api/photos/9c3a7d8b5c2f4f2ea7f4a6b54f74a3a1.jpg",
    "contentType": "image/jpeg",
    "sizeBytes": 245120
  }
  ```
- **`400 Bad Request`**: `VALIDATION_ERROR` (missing/empty file, exceeds 5 MB, unsupported format, or invalid JPG/PNG signature)
- **`401 Unauthorized`**: `UNAUTHORIZED`
- **`403 Forbidden`**: `FORBIDDEN`

---

### 6. `GET /api/photos/{fileName}` (`AllowAnonymous`)

Serves a previously uploaded report photo with its detected `image/jpeg` or `image/png` content type and `Cache-Control: public, max-age=86400`.

#### Responses
- **`200 OK`**: raw image bytes (`image/jpeg` or `image/png`)
- **`404 Not Found`**: `NOT_FOUND` (invalid filename or photo does not exist)

---

## Sprint 2 Endpoints — Categories, Reporting, Proximity & Initial Profile

### 7. `GET /api/categories` (`Authorize(Policy = "ActiveAccount")`)

Returns all predefined report categories ordered by `id`.

#### Response (`200 OK`)
```json
[
  { "id": 1, "name": "Străzi / Alei / Trotuare / Poduri" },
  { "id": 2, "name": "Iluminat public" }
]
```

---

### 8. `GET /api/reports` (`Authorize(Policy = "ActiveAccount")`)

Lists non-deleted reports with optional query filters. **Strictly GDPR-anonymous**: reporter identity (`authorId`, `fullName`, `email`) is never returned.

- **Query parameters**:
  - `search`: substring match on `description` or `categoryName`
  - `categoryId`: integer category filter
  - `status`: `Registered` | `InReview` | `InProgress` | `Resolved` | `Rejected` | `Duplicate`
  - `hideResolved`: `true` | `false` (default `false`)
  - `sort`: `newest` (default) | `oldest`

#### Response (`200 OK`)
```json
[
  {
    "id": 12,
    "categoryId": 1,
    "categoryName": "Străzi / Alei / Trotuare / Poduri",
    "description": "Groapă periculoasă pe banda 1",
    "severity": 4,
    "latitude": 44.430000,
    "longitude": 26.100000,
    "photoPath": "/api/photos/9c3a7d8b5c2f4f2ea7f4a6b54f74a3a1.jpg",
    "createdAt": "2026-12-10T10:00:00Z",
    "status": "Registered",
    "statusDate": "2026-12-10T10:00:00Z",
    "confirmations": 1,
    "denials": 0,
    "heatScore": 45
  }
]
```

---

### 9. `GET /api/reports/{id}` (`Authorize(Policy = "ActiveAccount")`)

Returns a single GDPR-anonymous `ReportDto` or **`404 Not Found`** if missing/deleted.

---

### 10. `POST /api/reports` (`Authorize(Roles = "Citizen", Policy = "ActiveAccount")`)

Creates a new report or handles spatial duplicate detection against open reports (`Registered`, `InReview`, `InProgress`) in the **same category** using Haversine distance:

#### Request Body
```json
{
  "categoryId": 1,
  "description": "Groapă periculoasă pe banda 1",
  "severity": 4,
  "latitude": 44.430000,
  "longitude": 26.100000,
  "photoPath": "/api/photos/9c3a7d8b5c2f4f2ea7f4a6b54f74a3a1.jpg",
  "forceCreate": false
}
```

#### Proximity Rules & Responses
- **`< 10m` from an open same-category report**:
  - Another citizen's report not yet voted on → auto-confirms it and returns **`200 OK`** (`outcome: "AutoConfirmed"`, `+2 XP`):
    ```json
    {
      "outcome": "AutoConfirmed",
      "message": "Există deja o sesizare similară la mai puțin de 10m. Aceasta a fost confirmată automat!",
      "report": { "...": "..." },
      "currentXp": 12,
      "currentLevel": 1,
      "leveledUp": false
    }
    ```
  - Own report (`DUPLICATE_OWN_REPORT`) or already voted (`ALREADY_CONFIRMED`) → **`409 Conflict`**.
- **`10–50m` from an open same-category report (`forceCreate: false`)**:
  - Returns **`409 Conflict`** (`NEARBY_DUPLICATE_WARNING`) for modal `E6`:
    ```json
    {
      "code": "NEARBY_DUPLICATE_WARNING",
      "message": "Există deja o sesizare similară la 24.5 m distanță. Doriți să o confirmați?",
      "nearbyReport": {
        "report": { "...": "..." },
        "distanceMeters": 24.5
      }
    }
    ```
- **`> 50m` (or `10–50m` with `forceCreate: true`)**:
  - Creates the report atomically via `usp_CreateReport` and returns **`201 Created`** (`outcome: "Created"`, `+10 XP`).
- **Daily limit (> 5 reports/day)**: enforced by SQL trigger `50019` → **`400 Bad Request`** (`BUSINESS_RULE_VIOLATION`).

---

### 11. `POST /api/reports/{id}/confirm` (`Authorize(Roles = "Citizen", Policy = "ActiveAccount")`)

Confirms an open report (used by modal `E6` **„Confirmă”** button). Returns **`200 OK`** with `CreateReportResponse` (`outcome: "Confirmed"`, updated XP/Level/LeveledUp).

---

### 12. `GET /api/profile` (`Authorize(Roles = "Citizen", Policy = "ActiveAccount")`)

Returns the authenticated citizen's XP, Level, counts, and `"myReports"` list (initial Sprint 2 profile `E8`).

#### Response (`200 OK`)
```json
{
  "userId": 2,
  "fullName": "Ion Popescu",
  "email": "ion@example.com",
  "xp": 30,
  "level": 1,
  "nextLevelXp": 100,
  "createdReportsCount": 3,
  "votesCount": 0,
  "resolvedReportsCount": 0,
  "myReports": [ { "...": "..." } ]
}
```

---

## Sprint 3 Endpoints — Voting, Authority Lifecycle, History & City Health

### 13. `GET /api/reports/{id}` & `GET /api/reports/{id}/history` (`Authorize(Policy = "ActiveAccount")`)

- `GET /api/reports/{id}` returns the GDPR-anonymous `ReportDetailsDto` (all `ReportDto` fields plus chronological `history`, `latestAuthorityNote`, `currentUserVote`, and `isOwnReport`).
- `GET /api/reports/{id}/history` returns the chronological list of status/lifecycle entries from `vReportHistory`.
- `GET /api/reports` also supports `sort=heat_desc` (`heat`) / `heat_asc` and optional `page` + `pageSize` (returning `X-Total-Count`, `X-Page`, `X-Page-Size` headers).

---

### 14. `POST /api/reports/{id}/votes` (`Authorize(Roles = "Citizen", Policy = "ActiveAccount")`)

Records a `Confirm` or `Deny` vote on an open report (`E7`). `POST /api/reports/{id}/confirm` delegates directly to this endpoint with `type: "Confirm"`.

#### Request Body
```json
{
  "type": "Confirm"
}
```

#### Responses
- **`200 OK`**: `CreateReportResponse` with updated `report` (`confirmations`, `denials`, `heatScore`) and voter `currentXp`, `currentLevel`, `leveledUp`.
- **`400 Bad Request`**: `VALIDATION_ERROR` (invalid vote type) or `BUSINESS_RULE_VIOLATION` (report is not open).
- **`404 Not Found`**: `NOT_FOUND`.
- **`409 Conflict`**: `SELF_VOTE_NOT_ALLOWED` (author voting on own report) or `ALREADY_VOTED` (duplicate vote).

---

### 15. `GET /api/authority/reports` (`Authorize(Roles = "Authority", Policy = "ActiveAccount")`)

Paginated Authority intervention queue (`E9`), sorted descending by `heatScore` by default (`sort=heat_desc`).

- **Query parameters**: `search`, `categoryId`, `status`, `hideResolved`, `sort` (`heat_desc` | `heat_asc` | `newest` | `oldest`), `page` (default `1`), `pageSize` (default `20`, max `100`).

#### Response (`200 OK`)
```json
{
  "items": [ { "...": "..." } ],
  "totalCount": 14,
  "page": 1,
  "pageSize": 20,
  "totalPages": 1
}
```

---

### 16. `PUT /api/authority/reports/{id}/status` (`Authorize(Roles = "Authority", Policy = "ActiveAccount")`)

Advances a report along the sequential remediation lifecycle (`E10` / `E11`):
- `Registered` → `InReview`
- `InReview` → `InProgress` | `Rejected` | `Duplicate`
- `InProgress` → `Resolved`

#### Request Body
```json
{
  "newStatus": "InReview",
  "note": "Sesizarea a fost preluată pentru verificare în teren."
}
```

#### Responses
- **`200 OK`**: `{ "message": "...", "report": { /* ReportDetailsDto with updated history */ } }`
- **`400 Bad Request`**: `VALIDATION_ERROR` (missing/empty `note` or invalid `newStatus`) or `BUSINESS_RULE_VIOLATION` (illegal transition).
- **`403 Forbidden`**: `FORBIDDEN` / `INSTITUTION_NOT_APPROVED`.
- **`404 Not Found`**: `NOT_FOUND`.

---

### 17. `GET /api/cityhealth` (`Authorize(Policy = "ActiveAccount")`)

Returns the 30-day City Health percentage and visual tier (`Degraded` `<40`, `Renovation` `40–69`, `Green` `>=70`) computed by `vCityHealth`.

#### Response (`200 OK`)
```json
{
  "cityHealth": 75,
  "tier": "Green"
}
```

---

### 18. `PUT /api/account/profile` & `PUT /api/account/password` (`Authorize(Policy = "ActiveAccount")`)

Allows any authenticated user (`Citizen`, `Authority`, or `Admin`) to update their display name or password without altering their role.

- **`PUT /api/account/profile`**: `{ "fullName": "Ion Popescu" }` → `200 OK` with updated `UserSummaryDto`.
- **`PUT /api/account/password`**: `{ "currentPassword": "...", "newPassword": "..." }` → `200 OK` (`400 INVALID_CURRENT_PASSWORD` if current password does not match; `400 VALIDATION_ERROR` if `< 8` chars or unchanged).

---

### 19. Authority Coverage Zones & Email Fallback (`GET /api/zones`, `GET /api/zones/resolve`, `PUT /api/admin/members/{userId}/coverage`, `GET /api/authority/reports/coverage`)

- **`GET /api/zones`** (`AllowAnonymous`): Returns all administrative coverage zones (`BUC_ALL`, `Sector 1`–`Sector 6`) with `[lat, lon]` polygon coordinates.
- **`GET /api/categories`** (`AllowAnonymous`): Returns all issue categories (also used in the Authority registration form).
- **`POST /api/auth/register`**: Accepts optional `requestedZoneIds` and `requestedCategoryIds` when registering an `Authority` account; proposals are visible to Admin in `E12` and only take effect on routing once approved.
- **`GET /api/zones/resolve?lat={lat}&lon={lon}&categoryId={id}`** (`ActiveAccount`): Resolves the sector for `(lat, lon)`, the responsible approved authority (if any), or the external contact email used for automatic fallback dispatch.
- **`PUT /api/admin/members/{userId}`** (`Admin`): Supports optional `zoneIds` and `categoryIds` when approving an institutional account.
- **`PUT /api/admin/members/{userId}/coverage`** (`Admin`): Updates an institution's assigned `zoneIds` and `categoryIds` (both pending and approved; empty list = covers all zones/categories).
- **`GET / POST / PUT /{id} / DELETE /{id}` `/api/admin/external-contacts`** (`Admin`): Manages the fallback directory of official institutional emails (`zoneId`, optional `categoryId`, `institutionName`, `email`) used when no approved in-app authority covers a report.
- **`GET /api/authority/reports?scope=assigned|all`** (`Authority`): Filters by the logged-in institution's assigned zones & categories by default (`scope=assigned`), or returns the entire city (`scope=all`).
- **`GET /api/authority/reports/coverage`** (`Authority`): Returns the logged-in institution's assigned zones and categories.
- **Automatic Email Fallback**: When a new report is created and no approved institution covers its `(zone, category)`, the backend sends an anonymized notification email via SMTP (`SMTP_HOST`/`SMTP_PORT`, or logs it if SMTP is unconfigured) and records the dispatch in `ReportEmailDispatches`, returned on `GET /api/reports/{id}` as `emailDispatch`.


