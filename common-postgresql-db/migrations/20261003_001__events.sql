CREATE TABLE auth.event_messages
(
    event_message_id BIGINT PRIMARY KEY,
    event_id         UUID         NOT NULL,
    incoming         BOOLEAN      NOT NULL,
    source           VARCHAR(100) NOT NULL,
    entity_type      VARCHAR(100) NOT NULL,
    entity_id        VARCHAR(100) NOT NULL,
    action           VARCHAR(20)  NOT NULL,
    payload          JSONB,
    occurred_at      TIMESTAMPTZ  NOT NULL,
    created_at       TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    processed_at     TIMESTAMPTZ,
    CONSTRAINT uq_event_message UNIQUE (incoming, event_id)
);
CREATE SEQUENCE auth.event_message_id_seq OWNED BY auth.event_messages.event_message_id;
ALTER TABLE auth.event_messages ALTER COLUMN event_message_id SET DEFAULT nextval('auth.event_message_id_seq');

CREATE INDEX idx_event_message_pending ON auth.event_messages (event_message_id) WHERE incoming = false AND processed_at IS NULL;

CREATE TABLE stock_market.event_messages
(
    event_message_id BIGINT PRIMARY KEY,
    event_id         UUID         NOT NULL,
    incoming         BOOLEAN      NOT NULL,
    source           VARCHAR(100) NOT NULL,
    entity_type      VARCHAR(100) NOT NULL,
    entity_id        VARCHAR(100) NOT NULL,
    action           VARCHAR(20)  NOT NULL,
    payload          JSONB,
    occurred_at      TIMESTAMPTZ  NOT NULL,
    created_at       TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    processed_at     TIMESTAMPTZ,
    CONSTRAINT uq_event_message UNIQUE (incoming, event_id)
);

CREATE SEQUENCE stock_market.event_message_id_seq OWNED BY stock_market.event_messages.event_message_id;

ALTER TABLE stock_market.event_messages
    ALTER COLUMN event_message_id SET DEFAULT nextval('stock_market.event_message_id_seq');

CREATE INDEX idx_event_message_pending
    ON stock_market.event_messages (event_message_id)
    WHERE incoming = false AND processed_at IS NULL;