CREATE TABLE auth.leader
(
    id INT PRIMARY KEY,
    renew_time TIMESTAMP,
    acquire_time TIMESTAMP,
    node_id VARCHAR(255)
);

INSERT INTO auth.leader (id, renew_time, acquire_time)
VALUES (1, now(), now());

CREATE TABLE stock_market.leader
(
    id INT PRIMARY KEY,
    renew_time TIMESTAMP,
    acquire_time TIMESTAMP,
    node_id VARCHAR(255)
);

INSERT INTO stock_market.leader (id, renew_time, acquire_time)
VALUES (1, now(), now());
