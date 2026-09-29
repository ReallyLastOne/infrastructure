ALTER DATABASE stock_collector SET timezone TO 'UTC';
CREATE EXTENSION IF NOT EXISTS timescaledb;
CREATE ROLE stock_collector LOGIN PASSWORD '${dbAppPassword}';

CREATE SCHEMA IF NOT EXISTS stock_collector;

GRANT CONNECT ON DATABASE stock_collector TO stock_collector;
GRANT USAGE ON SCHEMA stock_collector TO stock_collector;

GRANT CREATE ON SCHEMA stock_collector TO stock_collector;

GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA stock_collector TO stock_collector;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA stock_collector TO stock_collector;

ALTER DEFAULT PRIVILEGES IN SCHEMA stock_collector GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO stock_collector;
ALTER DEFAULT PRIVILEGES IN SCHEMA stock_collector GRANT USAGE, SELECT ON SEQUENCES TO stock_collector;