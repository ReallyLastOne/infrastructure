# rabbitmq

Single-node RabbitMQ 4.2.3 (management build), built from a local `Dockerfile` — not the stock image — solely to add `gettext` (`envsubst`), used to substitute `${VAR}` placeholders in `definitions-template.json` into the `definitions.json` the management plugin loads (see `rabbitmq.conf`'s `management.load_definitions`).

## Per-module vhost layout

- Everything platform-specific lives in vhost `/platform` (the default `/` vhost exists only for the admin user).
- One RabbitMQ user per owning module (`auth`, `stock-market` today), plus `${ADMIN_RABBITMQ_USER}` (full admin) and `${PLATFORM_RABBITMQ_USER}` (management-tagged, full access to `/platform`).
- A module's user gets `configure`/`write`/`read` permission regexes scoped to its own resource prefix:
  ```json
  { "user": "${AUTH_RABBITMQ_USER}", "vhost": "/platform",
    "configure": "^auth\\..*", "write": "^auth\\..*|data-modification", "read": "^auth\\..*" }
  ```
  A new module follows the same shape: its own `^<module>\..*` prefix, plus `|data-modification` on `write` (and on `read` too if it consumes from the shared exchange, as `stock-market` does).

## Shared cross-module events

- `data-modification` is a single durable topic exchange in `/platform` for events that cross module boundaries.
- Routing key convention: `<source-module>.<entity>.<action>` — e.g. `auth.users.*`.
- A module-owned queue that listens for these follows `<owning-module>.<entity>` naming (e.g. `stock-market.users`), declared `durable`, with `x-queue-type: quorum` and `x-single-active-consumer: true`, bound to `data-modification` with the routing-key pattern it cares about.
- Adding a new cross-module subscription means adding the queue, a binding, and (if needed) widening the consuming module's `read` regex — all in `definitions-template.json`.

## Applying definition changes

- `definitions-template.json` is only read at container start (`cluster-entrypoint.sh` runs `envsubst` once, before RabbitMQ boots). Editing it while the container is running has no effect.
- RabbitMQ persists its own metadata into the `rabbitmq-data` volume once it has booted — for local dev, a definitions change needs `docker compose down -v` + `up` (not just a restart) to actually take hold, since the volume's on-disk state otherwise wins.
- New users/queues/exchanges need a matching `${VAR}` added both in `definitions-template.json` and in `.env` (and `environment:` in `docker-compose.yml` for user credentials).

## Clustering

- `cluster-entrypoint.sh` supports joining a cluster via `JOIN_CLUSTER_HOST` (skips definitions substitution, calls `rabbitmqctl join_cluster`), but the current compose runs a single node — this path exists for scaling out, it is not in active use.

## Plugins

- Enabled plugins are the literal Erlang list in `rabbit_enabled_plugins` (`amqp1_0`, `management`, `web_dispatch`, `management_agent`, `stomp`). Enabling another plugin means adding it to that file, not running `rabbitmq-plugins enable` by hand — the plugin set here is file-driven and a hand-enabled plugin would not survive a volume recreation.
