# FamilyRx architecture

## 3. Deployment and software architecture — Approved baseline

| Layer | Approved technology |
|---|---|
| Frontend | React, TypeScript, Tailwind CSS, shadcn/ui, Lucide |
| Backend | Python, FastAPI |
| Patient storage | SQLite |
| Local full-text search | SQLite FTS5 |
| Schema migrations | Alembic |
| Reference sources | RxNorm, ICD-10-CM, FDA NDC, local terminology |
| Web application | Responsive PWA; compiled frontend served by backend |
| Runtime | One Docker container; Docker Compose |
| Repository/distribution | GitHub, GHCR |
| Authentication | Local username/password; optional TOTP |
| Private access | HTTPS via Tailscale or existing internal reverse proxy; no unauthenticated public medical record URLs |

**Proposed implementation choices:** Vite for frontend builds; SQLAlchemy 2.x ORM plus explicit transactions and Alembic; Pydantic request/response models; Uvicorn ASGI server; secure same-origin cookie sessions instead of browser-stored tokens; one worker initially to reduce SQLite concurrency and background-job coordination complexity. Pin reviewed dependency versions in lock files; no additional long-lived service, Redis, separate Postgres or cloud dependency. Select exact versions at development time after compatibility checks; these are proposed choices, not approval for extra infrastructure.

```mermaid
flowchart TD
    A[Desktop browser] --> C[Private HTTPS via LAN or Tailscale]
    B[Mobile browser / installed PWA] --> C
    C --> E
    subgraph D[Single FamilyRx container]
      E[Compiled React UI] --> F[FastAPI versioned REST API]
      F --> G[Authentication / profile authorization]
      G --> H[Domain services and repositories]
      H --> I[Patient SQLite database + FTS]
      H --> J[Separate local reference catalog databases]
      H --> K[Private attachments]
      H --> L[Export and backup service]
    end
    I --> M[Persistent data mount]
    J --> M
    K --> M
    L --> M
```

The frontend is not a security boundary. Every request is authenticated and authorized on the backend before reading or modifying private data. Do not embed medical records in public JS/static files. The runtime image contains code, built assets and non-sensitive configuration only; actual records and secrets stay on the user's server.

### 3.1 Modules and boundaries

- `auth`, `users`, `permissions`, `profiles` — security and profile ownership.
- `medications`, `conditions`, `allergies`, `history`, `devices`, `precautions`, `accessibility`, `contacts`, `insurance`, `directives`, `notes` — profile-owned data.
- `directories` — reusable providers/pharmacies/hospitals and their profile links.
- `catalogs` — offline read/search, import and update of terminology; separate catalog storage.
- `documents`, `summaries`, `search`, `reconciliation` — authorization-aware cross-cutting features.
- `administration`, `backups`, `audit`, `health` — admin operations and non-sensitive health endpoint.

Suggested folder separation: `frontend/` (app, components, pages, feature modules, accessibility and UI tests), `backend/app/` (api/v1 routers, domain services, models, repositories, schemas, core/auth, catalogs, exports, jobs), `backend/alembic/`, `tests/`, `.github/workflows/`, `Dockerfile`, `docker-compose.yml`, `.env.example`, `README.md`, `LICENSE`, specification docs and `AGENTS.md`. No scanner module. Exact package layout may vary after review; no scope changes.

## 6. API architecture — Approved versioned REST baseline, proposed routes below

Base path `/api/v1`. JSON request/response for records; multipart for attachments; streaming downloads for approved exports/backups; FastAPI/OpenAPI documentation with no sensitive examples. Production interactive docs may be disabled or protected. Standard errors with request ID and safe messages; pagination, stable sort and filters on list endpoints. Request schemas use allowlisted fields and separate write/read models; explicit field-level permission checks for secrets/admin-only fields. Use idempotent actions where practical; optimistic concurrency ETag/If-Match or explicit `row_version` for edits; 409/412 on stale versions; 422 validation errors. All write operations return committed state; no success on failed transaction.

| Route family | Methods and responsibilities (proposed concrete design) | Auth |
|---|---|---|
| `/setup/status`, `/setup/admin` | GET initialization status without secrets; POST first-admin bootstrap once | Private bootstrap mechanism |
| `/auth/login`, `/auth/logout`, `/auth/me` | POST login/logout, GET own current identity | Login public/private gateway; other routes session |
| `/auth/password`, `/auth/totp/enroll`, `/auth/totp/verify`, `/auth/totp/disable`, `/auth/sessions` | Own password, 2FA lifecycle, own session management | Authenticated, appropriate reauth |
| `/members` | GET authorized list, POST profile | GET scoped; create admin |
| `/members/{member_id}` | GET/PATCH profile, archive/delete via explicit action | GET RO/RW/admin; edit RW/admin; profile deletion admin |
| `/members/{member_id}/medications` | GET list/filter, POST initial record | RO read, RW write, admin |
| `/medications/{id}` | GET current prescription, PATCH creates new version | Resolve ownership; RO read, RW write, admin |
| `/medications/{id}/versions`, `/medications/{id}/versions/{version_id}` | GET immutable history | RO/RW/admin scoped |
| `/medications/{id}/discontinue`, `/medications/{id}/hold`, `/medications/{id}/archive` | POST explicit status/version or archive transition | RW/admin scoped |
| `/members/{member_id}/reconciliations` | GET review history, POST verified version selection | RO read, RW/admin write |
| `/members/{member_id}/conditions`, `/conditions/{id}` | GET/POST, GET/PATCH, explicit archive/resolve | Profile scoped |
| `/members/{member_id}/allergies`, `/allergies/{id}` | GET/POST, GET/PATCH, reaction edits, explicit archive; allergy knowledge-state update | Profile scoped |
| `/members/{member_id}/{resource}` | History, devices, precautions, accessibility, contacts, insurance, directives, notes (use explicit routers rather than unvalidated generic route) | Profile scoped |
| `/providers`, `/pharmacies`, `/hospitals` | Authorized directory suggestions. For providers/pharmacies, RW may create within an assigned profile. Shared edits and archival require admin | Admin/manage; scoped standard users |
| `/members/{member_id}/providers`, `/pharmacies`, `/hospitals` under member | List/attach/unlink profile-directory association, update profile notes and preferred pharmacy | RO read, RW/admin write |
| `/catalogs/medications`, `/catalogs/conditions`, `/catalogs/ndc`, `/catalogs/terms` | GET local catalog search, autocomplete, product/form/strength details | Authenticated |
| `/search` | POST global search query; return scoped matches and counts | Authenticated, profile scoped |
| `/members/{member_id}/attachments`, `/attachments/{id}/content` | POST upload, GET metadata/bytes, authorized archive/remove association | RO read, RW/admin write; hard-delete admin |
| `/members/{member_id}/summary`, `/exports` | GET authorized summary preview, POST explicitly chosen sections/render PDF or CSV; only scoped data | RO/RW/admin |
| `/members/{member_id}/imports/medications` | POST dry-run validate then explicit confirm CSV | RW/admin |
| `/admin/users`, `/admin/users/{id}/grants`, `/admin/users/{id}/sessions` | Manage accounts, roles, reset, revoke, per-profile access | Admin only |
| `/admin/catalogs`, `/admin/catalogs/{name}/check`, `/admin/catalogs/{name}/update` | Local versions, update checks/import/activation/rollback | Admin only |
| `/admin/backups`, `/admin/backups/{id}/download`, `/admin/restore` | Create/list/download/validate/restore archive; reauth as appropriate | Admin only |
| `/admin/settings`, `/admin/audit`, `/admin/jobs` | Config, restricted audit, maintenance status | Admin only |
| `/health` | GET basic service readiness without names, counts, DB paths, versions of medical data, secrets or PHI | Minimal unauthenticated readiness allowed on private network |

The original health path is `/api/v1/health` and should remain available for Uptime Kuma. No `/scan` endpoint. Exact route spelling, verbs and payload schemas are proposals; preserve approved domain functionality and permissions if refining. Profile resource path IDs and payload IDs must agree; do not let a client overwrite `member_id`, creator, role or grant by mass assignment. For exports, recheck authorization when generating and delivering file; avoid background jobs continuing after access revoked. Health response should be minimal (e.g. `{"status":"ok"}` or non-2xx if unavailable), not a privileged diagnostic route.

### 8.1 Approved storage layout, extended for NDC (proposed)

```text
/opt/familyrx/
├── docker-compose.yml
├── .env                         # restricted permissions, never committed
└── data/                        # single persistent mount, inside container /data
    ├── database/
    │   └── familyrx.db          # patient/identity/audit/settings; SQLite sidecars as needed
    ├── catalogs/
    │   ├── rxnorm.db
    │   ├── icd10cm.db
    │   └── ndc.db               # separate file proposed
    ├── attachments/
    │   ├── profiles/
    │   ├── medications/
    │   ├── prescriptions/      # optional stored photos/documents only, NO scanning
    │   └── directives/
    ├── backups/
    └── logs/                   # minimized non-sensitive operational logs
```

Use one persistent data mount; runtime user non-root inside container; permissions restricted; avoid including secrets in image or repository. Application secrets and encryption keys should be controlled by deployment owner, outside patient database, backed up securely under a documented recovery procedure. Do not store live database on shared network storage. No mount assumptions until host inspected.

### 8.4 Initial SweenLab deployment plan (proposed resource estimates)

| Parameter | Intended starting point |
|---|---|
| Host | ChaosGremlin (proposed target) |
| LXC hostname | `familyrx` |
| Distribution | Debian 13 |
| CPU | 1 vCPU |
| RAM | 512 MB starting estimate |
| Swap | 256 MB starting estimate |
| Disk | 4 GB initial estimate; verify catalog/backup growth before allocation |
| LXC | Unprivileged, nesting as Docker requires |
| MTU | 1450 in keeping with the current SweenLab private network |
| Port | 8080 proposed |
| Access | Private LAN/Tailscale, HTTPS; no public exposure |
| Compose filename | `docker-compose.yml` |
| Timezone | America/New_York deployment default; store clinical dates and UTC timestamps correctly |

Resource estimates are not confirmed minimum requirements. RxNorm/NDC/ICD catalog imports, Argon2id, PDF generation, staged updates and encrypted backups may require more RAM/disk; measure on target, propose changes before modifying allocation. Confirm actual VMID/IP, local disk path, UID/GID mapping, HTTPS mechanism, backup destination and secret handling with owner at deployment time. No VMID, IP, GitHub account or registry image is invented. Do not alter current homelab network/firewall/storage configuration or deploy on any host without owner request.

Illustrative compose only — image does not exist yet:

```yaml
services:
  familyrx:
    image: ghcr.io/<approved-owner>/familyrx:<approved-release>
    container_name: familyrx
    restart: unless-stopped
    ports:
      - "8080:8080"
    environment:
      TZ: America/New_York
    env_file:
      - .env
    volumes:
      - ./data:/data
```

The eventual compose may bind to a private interface and apply non-root/read-only root filesystem settings where compatible, after verification. Document first-start bootstrap, HTTPS, upgrading, backups and recovery. Do not paste this placeholder image into a production deployment. Avoid `latest` as the only release tag; publish versioned images with reviewed upgrade instructions. GHCR credentials and GitHub owner remain to be supplied/confirmed. Use MIT license template only after copyright holder/year is confirmed; do not invent ownership.
