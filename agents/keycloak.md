# keycloak

Keycloak 26.5, identity provider for the platform. It is not a standalone service with its own database — it stores state in the `keycloak` schema of [[common-postgresql-db]] via the `keycloak` role, so `common-postgresql-db-flyway` must already have created that role/schema before this container can start cleanly.

## Realm config

- The whole realm (clients, roles, flows, users) lives in `./import/platform-realm.json`, loaded on every boot by `start -v --import-realm`.
- That file is generated, not hand-authored: make realm changes through the Keycloak admin console (`http://localhost:8180`), then re-export it and overwrite `platform-realm.json`. Hand-editing the JSON directly is only safe for small, self-contained fields (e.g. a client's `redirectUris`) — touching flows, mappers, or internal IDs by hand risks producing an import Keycloak rejects.
- Changes to the realm file only take effect on container recreation; editing it while the container is already running (and has already imported) does nothing until the next `--import-realm` boot.

## Local-dev settings — intentional, keep as-is

- `KC_HTTP_ENABLED: true`, `KC_HOSTNAME_STRICT_HTTPS: false`, `KC_HOSTNAME_STRICT: false` — plain HTTP, on purpose, for local dev. A prod-facing TLS/strict-hostname setup belongs in a separate compose override, not this file.
- `KC_HOSTNAME: localhost` + `KC_HOSTNAME_PORT: 8180` + host port mapping `8180:8180` — a non-default port, chosen to avoid clashing with other services on the network that may use `8080`.
- Admin bootstrap credentials come from `${KEYCLOAK_ADMIN}` / `${KEYCLOAK_ADMIN_PASSWORD}` — these only take effect the first time the admin user is provisioned; rotating the `.env` value afterward won't change an already-created admin's password.

## Container

- `depends_on: common-postgresql-db` is a start-order hint only (no `condition: service_healthy`) — it does not wait for the `common-postgresql-db-flyway` migration to finish. If Keycloak fails on boot with a missing-schema error, start `common-postgresql-db` and its flyway migration first (see root `README.md`).
- The health check hits `/health/ready` over a raw TCP socket (no `curl`/`wget` in the image) — keep that pattern if the health check ever needs adjusting.
