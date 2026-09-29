CREATE TABLE stock_collector.finnhub_trades
(
    trade_id BIGINT GENERATED ALWAYS AS IDENTITY,
    c TEXT,
    p NUMERIC,
    s VARCHAR(20),
    t BIGINT,
    v NUMERIC,
    PRIMARY KEY (trade_id, t)
);

SELECT create_hypertable('stock_collector.finnhub_trades', by_range('t', 3600000));

CREATE INDEX idx_finnhub_trades_t ON stock_collector.finnhub_trades (t);
CREATE INDEX idx_finnhub_trades_s ON stock_collector.finnhub_trades (s);
CREATE INDEX idx_finnhub_trades_t_ts ON stock_collector.finnhub_trades ((to_timestamp(t)));
CREATE INDEX idx_finnhub_trades_symbol_time ON stock_collector.finnhub_trades (s, t DESC);

CREATE TABLE stock_collector.trade_statistics
(
    start_timestamp TIMESTAMP NOT NULL,
    end_timestamp TIMESTAMP NOT NULL,
    volume NUMERIC,
    max_price NUMERIC,
    min_price NUMERIC,
    avg_price NUMERIC,
    open_price NUMERIC,
    close_price NUMERIC,
    symbol VARCHAR(20) NOT NULL
);

CREATE UNIQUE INDEX idx_start_tmstp_end_tmstp
    ON stock_collector.trade_statistics (start_timestamp, end_timestamp, symbol);

CREATE TABLE stock_collector.leader
(
    id INT PRIMARY KEY,
    renew_time TIMESTAMP,
    acquire_time TIMESTAMP,
    node_id VARCHAR(255)
);

INSERT INTO stock_collector.leader (id, renew_time, acquire_time)
VALUES (1, now(), now());

CREATE VIEW stock_collector.v_trades AS
SELECT
    trade_id,
    c AS conditions,
    p AS price,
    s AS symbol,
    t AS trade_timestamp,
    v AS volume
FROM stock_collector.finnhub_trades;

CREATE VIEW stock_collector.v_trade_statistics AS
SELECT * FROM stock_collector.trade_statistics;

CREATE OR REPLACE PROCEDURE stock_collector.calculate_trade_statistics(
    p_start_millis BIGINT,
    p_end_millis BIGINT
)
LANGUAGE plpgsql
AS $$
BEGIN
INSERT INTO stock_collector.trade_statistics (
    start_timestamp,
    end_timestamp,
    volume,
    max_price,
    min_price,
    avg_price,
    open_price,
    close_price,
    symbol
)
SELECT
    to_timestamp(p_start_millis / 1000.0),
    to_timestamp(p_end_millis / 1000.0),
    SUM(v),
    MAX(p),
    MIN(p),
    AVG(p),
    (ARRAY_AGG(p ORDER BY t ASC))[1],
        (ARRAY_AGG(p ORDER BY t DESC))[1],
        s
FROM stock_collector.finnhub_trades
WHERE t >= p_start_millis
  AND t < p_end_millis
GROUP BY s
ON CONFLICT (start_timestamp, end_timestamp, symbol)
    DO UPDATE SET
    volume = EXCLUDED.volume,
           max_price = EXCLUDED.max_price,
           min_price = EXCLUDED.min_price,
           avg_price = EXCLUDED.avg_price,
           open_price = EXCLUDED.open_price,
           close_price = EXCLUDED.close_price;
END;
$$;

GRANT SELECT, INSERT, UPDATE, DELETE ON stock_collector.finnhub_trades TO stock_collector;
GRANT SELECT, INSERT, UPDATE, DELETE ON stock_collector.trade_statistics TO stock_collector;
GRANT SELECT, UPDATE ON stock_collector.leader TO stock_collector;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA stock_collector TO stock_collector;
GRANT EXECUTE ON PROCEDURE stock_collector.calculate_trade_statistics(BIGINT, BIGINT) TO stock_collector;
