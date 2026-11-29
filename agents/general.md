# General

## Setup

This is a local developer setup: plain HTTP, credentials committed in `.env`, single-node services. Production hardening (TLS, secrets management, multi-node, strict hostnames) belongs in a separate deployment configuration; it gets added here when a task explicitly asks for it.

## Migration workflow (`common-postgresql-db`, `stock-collector-db`)

- Before writing a new migration, list the files already in that module's `migrations/`, find the highest `NNN` suffix already used for today's `YYYYMMDD`, and continue from there — `NNN` is per-day, not a global counter.
- A migration file that has already been applied to a running instance is fixed forward with a new migration — Flyway checksums reject a changed already-applied file.

## Access verification (all modules)

- Every new or changed resource gets an explicit check of who can and cannot reach it: Postgres `GRANT`s for a new table/view/sequence/procedure, RabbitMQ permission regexes for a new user/queue/exchange, Keycloak role/client scope for a new client or role.
- Views are the highest-risk spot in `common-postgresql-db` and `stock-collector-db`: a view is the one sanctioned path for cross-module/cross-schema reads, so its grant list is verified to match exactly the intended role set — the consumers that need it, and only them.

## Definition of done

A change is finished once:

1. SQL/config is syntactically valid.
2. It matches the conventions documented in the relevant `agents/<module>.md`.
3. Access has been verified per "Access verification" above.
4. It has actually been run and confirmed: for `common-postgresql-db` / `stock-collector-db`, the Flyway container logs a successful migration against a freshly started database (`docker compose --env-file .env up <db> <db>-flyway`); for `keycloak` / `rabbitmq`, the service boots healthy with the new config.
5. Every touched file is staged, per "Workflow" below.

## Key architectural decisions — settled

- `common-postgresql-db` PKs use a detached, owned sequence (`CREATE SEQUENCE ... OWNED BY` + `ALTER TABLE ... SET DEFAULT nextval(...)`). `stock-collector-db` uses `GENERATED ALWAYS AS IDENTITY` instead, because TimescaleDB hypertables require the partitioning column inside the primary key — the two schemes serve different modules, by design.
- `common-postgresql-db` is schema-per-module (`auth`, `stock_market`, `keycloak`): each role owns its own schema; a cross-module read is granted through an explicit view, as the one path for that access.
- Explicit `GRANT` statements are issued in every migration that creates an object, even though `ALTER DEFAULT PRIVILEGES` is already set once per schema — intentional belt-and-suspenders, kept as-is.

## Workflow

- Every file created or modified is staged with `git add` as part of the same change.
- Each touched file is staged individually by name.
- A migration and its matching `docker-compose.yml` / `.env` placeholder change (new role, new RabbitMQ user, etc.) are staged together as one change.
