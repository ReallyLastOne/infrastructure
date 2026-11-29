# infrastructure

Docker Compose definitions for the platform's local infrastructure — databases, message broker, and identity provider.

- `common-postgresql-db.md` — shared Postgres instance: migrations, schema-per-module isolation, grants, table shape, RBAC catalog, outbox/inbox, leader election.
- `stock-collector-db.md` — dedicated TimescaleDB instance: hypertables, chunking, indexes, retention, server-side aggregation, wire-format views.
- `keycloak.md` — identity provider container: realm config, local-dev settings.
- `rabbitmq.md` — message broker: per-module vhost/user layout, cross-module events exchange, applying definition changes.
- `general.md` — setup, migration workflow, access verification, definition of done, git staging.
