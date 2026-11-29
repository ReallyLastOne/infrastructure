# stock-collector-db

Dedicated TimescaleDB instance (`timescale/timescaledb:latest-pg17`, database `stock-collector`) for high-volume trade ingestion — deliberately separate from [[common-postgresql-db]] rather than another schema there, because this data is high-volume time-series, not relational app state. Exposed on host port `5433` (not `5432`) for that reason. Migrated by `stock-collector-db-flyway` against `./migrations`.

## Single-tenant simplicity

- Only one schema (`stock_collector`), one app role (`stock_collector`), one Flyway placeholder (`dbAppPassword` / `STOCK_COLLECTOR_DB_APP_PASSWORD`) — there is no multi-module isolation concern here like in `common-postgresql-db`. The schema-per-module pattern is worth importing once a second consumer actually shows up, not before.

## Hypertables

- Raw per-event ingestion tables are TimescaleDB hypertables, chunked on their time column:
  ```sql
  SELECT create_hypertable('stock_collector.finnhub_trades', by_range('t', 3600000));
  ```
  (`t` is epoch millis, `3600000` = 1-hour chunks.) A new raw ingestion table of meaningful write volume should get the same treatment, with its own chunk interval sized for its own rate; see "Chunk interval" below.
- The partitioning column must be part of the primary key, so the PK here is composite with an identity column rather than the detached-sequence pattern `common-postgresql-db` uses:
  ```sql
  trade_id BIGINT GENERATED ALWAYS AS IDENTITY,
  ...
  PRIMARY KEY (trade_id, t)
  ```
- Derived/aggregate tables (`trade_statistics`) and control tables (`leader`) are plain Postgres tables — only the raw ingestion table is a hypertable.

### Chunk interval

- `3600000` (1 hour) is a decision made specifically for `finnhub_trades`, sized to *its* ingestion rate — it is not a universal default. A new hypertable must have its own chunk interval chosen for its own expected write volume (TimescaleDB's own guidance is to target chunks that comfortably fit in memory, commonly tens of MB up to roughly a day's worth of data for low-volume tables — a low-frequency table should get a much longer interval than an hour, a higher-frequency one may need shorter).
- A new `create_hypertable` call gets its `by_range(...)` interval from an estimate of that table's own row/byte rate, done before the migration is written.

### Indexes on hypertables

- `finnhub_trades`' indexes are built to match its actual query patterns, not applied reflexively to every column — match new hypertable indexes to the queries that will actually run against them, following this same reasoning:
  - `idx_finnhub_trades_t` (`t`) — plain time-range scans.
  - `idx_finnhub_trades_s` (`s`) — "all trades for symbol X" without a time bound.
  - `idx_finnhub_trades_t_ts` (expression index on `to_timestamp(t)`) — queries that filter/compare using a real timestamp rather than the raw epoch-millis column.
  - `idx_finnhub_trades_symbol_time` (`s, t DESC`) — the composite that supports "latest N trades for symbol X," the most common per-symbol lookup shape.
- A hypertable is already implicitly chunked by time, so a lone index on the time column only helps within a chunk; a `(partition_key, time DESC)` composite is what serves "latest per entity" queries efficiently and should be the default pairing for any new per-entity hypertable, not an afterthought.

### Retention

- No retention or compression policy exists today — `finnhub_trades` accumulates indefinitely, and that is the current (possibly unintentional) state, not a confirmed product decision. A task that touches this surfaces the retention question explicitly rather than assuming an answer either way; an `add_retention_policy` / `add_compression_policy` added as a result is scoped to the specific table it is needed for.

## Server-side aggregation

- OHLCV-style rollups are computed in a stored procedure (`stock_collector.calculate_trade_statistics(p_start_millis, p_end_millis)`), upserting into `trade_statistics` with `ON CONFLICT (start_timestamp, end_timestamp, symbol) DO UPDATE`. New aggregation logic should stay server-side in a procedure like this rather than pulling raw trade rows into the application — the whole point of `trade_statistics` existing separately from `finnhub_trades` is to avoid that.

## Wire-format views

- `finnhub_trades` keeps the terse Finnhub field names (`c`, `p`, `s`, `t`, `v`); `v_trades` renames them to `conditions`, `price`, `symbol`, `trade_timestamp`, `volume` for application consumption. A new table mirroring an external API's cryptic column names should get a matching `v_<table>` descriptive view rather than making the app deal with the raw names.

## Grants

See `general.md` for the access-verification and definition-of-done checklist — it applies here.

- Same belt-and-suspenders convention as `common-postgresql-db`: `ALTER DEFAULT PRIVILEGES` is set once in `20260906_001__init.sql`, but every migration since still issues explicit `GRANT` statements on what it creates (tables, and `GRANT EXECUTE ON PROCEDURE ... TO stock_collector` for the stored procedure). Keep doing both.

## Leader election

- `stock_collector.leader` duplicates the same shape used in `common-postgresql-db`'s `auth`/`stock_market` schemas (`id INT PRIMARY KEY, renew_time, acquire_time, node_id`, one seed row `id = 1`) — this instance is standalone, so it cannot share the other database's leader table.
