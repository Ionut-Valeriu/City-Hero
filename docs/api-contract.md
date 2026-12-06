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
