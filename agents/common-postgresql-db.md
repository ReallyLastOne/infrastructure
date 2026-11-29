# common-postgresql-db

Shared Postgres 18.6 instance (`platform` database) holding one schema per consuming module: `auth`, `stock_market`, `keycloak`. Migrated by the `common-postgresql-db-flyway` service against `./migrations`.

## Migrations

See `general.md` for the migration-numbering and definition-of-done checklist — it applies here.

- Filename: `YYYYMMDD_NNN__description.sql` (no Flyway prefix letter — `sqlMigrationPrefix` is empty). `NNN` resets per day, it is not a global sequence.
- Flyway connects as the admin role (`COMMON_DB_ADMIN_USER`); it creates every object. App roles never run DDL themselves.
- A new app role needs a new Flyway placeholder: add `-placeholders.<name>Password=${X}` to `common-postgresql-db/docker-compose.yml`'s flyway `command:`, the matching `${X}` entry in `.env`, and `CREATE ROLE <role> LOGIN PASSWORD '${<name>Password}';` plus its own schema in a migration.

## Schema-per-module isolation

- Each role gets `CONNECT` on the database and `USAGE` + `CREATE` on its own schema only — never direct access to another module's schema.
- Cross-module reads go through an explicit view grant, never a schema grant: e.g. `auth.v_user_permissions` is `GRANT SELECT`'d to both `auth` and `stock_market`.
- `ALTER DEFAULT PRIVILEGES` is set once per schema in `20260906_001__init.sql`, but every later migration still issues explicit `GRANT ... ON <new tables/sequences> TO <role>` for anything it creates. Keep doing this instead of relying solely on the default-privileges rule.

### Schema dependency graph

- `auth` depends on nothing else in this database — it owns identity and the RBAC catalog outright.
- `stock_market` depends on `auth`, one-directionally: it reads `auth.v_user_permissions` to make authorization decisions. `auth` does not read anything from `stock_market`.
- `keycloak` has no SQL-level dependency on, or from, `auth`/`stock_market`. Its connection to `auth` is wired entirely at the application layer over OIDC (HTTP) — the integration stays there, not in a cross-schema grant at the database level.
- When adding a new table/view, state which of these two cases it is before writing the grant: a module-internal object (default — grant only to the owning role), or a new cross-module dependency (grant to the specific consuming role, and add it to this dependency graph).

### Public contract views vs internal views

Not every `v_*` view is meant to cross a schema boundary. Only grant `SELECT` to another role when that role is an intended consumer — check this list before adding a grant:

- **Public contract** (granted beyond the owning role today): `auth.v_user_permissions` — the sole view `stock_market` is allowed to read; it is the authorization contract between `auth` and the rest of the platform. Changing its output columns is a breaking change for every consumer, not just `auth`.
- **Internal-only** (granted only to the owning role): `auth.v_users`, `auth.v_user_list`, `auth.v_role_list`, `auth.v_permission_list`. These back `auth`'s own admin UI and stay `GRANT`-free for every other role until a real new consumer shows up; that consumer's actual need is what justifies the grant.
- Default for a new view is internal-only. Promoting a view to a public contract is a deliberate decision, not a side effect of a migration — call it out explicitly in the migration or PR description when it happens.

## Worked example: adding a new table

A new, module-internal, mutable table in `auth` (adapt schema/role for a different module), following every convention above:

```sql
-- migrations/20261201_001__widgets.sql
-- (first check migrations/ for the highest NNN already used for 20261201 — start after it)

CREATE TABLE auth.widgets
(
    widget_id   BIGINT PRIMARY KEY,
    name        VARCHAR(255) NOT NULL,
    created_by  VARCHAR(255) NOT NULL,
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    modified_by VARCHAR(255),
    modified_at TIMESTAMPTZ,
    deleted     BOOLEAN      NOT NULL DEFAULT FALSE,
    version     BIGINT       NOT NULL DEFAULT 0
);

CREATE SEQUENCE auth.widget_id_seq OWNED BY auth.widgets.widget_id;
ALTER TABLE auth.widgets ALTER COLUMN widget_id SET DEFAULT nextval('auth.widget_id_seq');

CREATE UNIQUE INDEX idx_widgets_name_unique_active ON auth.widgets (LOWER(name)) WHERE deleted = FALSE;

-- explicit grants, even though ALTER DEFAULT PRIVILEGES already covers this schema/role
GRANT SELECT, INSERT, UPDATE, DELETE ON auth.widgets TO auth;
GRANT USAGE, SELECT ON auth.widget_id_seq TO auth;

-- internal-only projection for the owning app — no grant to any other role
CREATE OR REPLACE VIEW auth.v_widget_list AS
SELECT widget_id, name
FROM auth.widgets
WHERE deleted = FALSE;

GRANT SELECT ON auth.v_widget_list TO auth;
```

Before calling this done, run the `general.md` definition-of-done checklist: valid SQL, matches the conventions above, grants checked against "who should/shouldn't see this," and the migration actually applied via `docker compose --env-file .env up common-postgresql-db common-postgresql-db-flyway`.

## Table shape

- Mutable, owned tables carry the audit columns every migration so far uses: `created_by VARCHAR(255) NOT NULL`, `created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()`, `modified_by VARCHAR(255)`, `modified_at TIMESTAMPTZ`, `deleted BOOLEAN NOT NULL DEFAULT FALSE`, `version BIGINT NOT NULL DEFAULT 0`. This is what the Java side's `AuditableEntity` maps onto — check the entity mapping in the owning app before dropping or renaming one of these.
- PK pattern is a `BIGINT PRIMARY KEY` with a detached, owned sequence:
  ```sql
  CREATE SEQUENCE auth.role_id_seq OWNED BY auth.roles.role_id;
  ALTER TABLE auth.roles ALTER COLUMN role_id SET DEFAULT nextval('auth.role_id_seq');
  ```
  not `GENERATED ALWAYS AS IDENTITY` — that's the [[stock-collector-db]] convention, used there because of hypertable partitioning.
- "Soft-delete, unique while active" pattern: `deleted BOOLEAN NOT NULL DEFAULT FALSE` plus `CREATE UNIQUE INDEX ... ON tbl (LOWER(name)) WHERE deleted = FALSE`.
- Read-only projections for the app layer are plain views named `v_<something>`, each with its own `GRANT SELECT` to whichever role(s) consume it.

## RBAC catalog (`auth` schema)

- `resources` / `actions` / `scopes` / `permissions` / `roles` / `user_roles` / `role_permissions` form a fixed catalog; new permissions are seeded by migration (`INSERT INTO auth.permissions ...`), not created at runtime.
- `auth.resources.description` is `NOT NULL` (added in `20261128_001__permission_descriptions.sql`) — any migration inserting a new resource must set it.
- `auth.v_permission_list`, `auth.v_role_list`, `auth.v_user_list`, `auth.v_user_permissions` back the admin UI and authz checks. Extending the catalog usually means extending one of these views too.

## Outbox/inbox (`event_messages`)

- Reliable event persistence per schema follows one fixed shape (see `20261003_001__events.sql`): `event_message_id BIGINT` PK with an owned sequence, `event_id UUID`, `incoming BOOLEAN`, `source`, `entity_type`, `entity_id`, `action`, `payload JSONB`, `occurred_at TIMESTAMPTZ NOT NULL`, `created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()`, `processed_at TIMESTAMPTZ`, `UNIQUE (incoming, event_id)`, and a partial index for pending outbound rows: `WHERE incoming = false AND processed_at IS NULL`.
- A module gaining this pattern for the first time copies this shape verbatim into its own schema rather than inventing a variant.

## Leader election (`leader`)

- Each schema that needs single-leader coordination gets its own `leader` table: `id INT PRIMARY KEY, renew_time TIMESTAMP, acquire_time TIMESTAMP, node_id VARCHAR(255)`, seeded with exactly one row (`id = 1`).

## Container

- Port `5432` on the host, network alias `common-postgresql-db` on the `platform` network, data volume `common-postgresql-data`. This is the one shared instance: a new module gets a schema here, and moves to its own container only once it has a real reason to be isolated (see [[stock-collector-db]] for when that's warranted).
