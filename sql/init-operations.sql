CREATE table if not exists operations (
    op_id SERIAL PRIMARY KEY,
    op_ts TIMESTAMP not null,
    op_type VARCHAR(20) NOT NULL,
    src_card_id BIGINT,
    dst_card_id BIGINT,
    amount numeric(14,2) not null,
    currency VARCHAR(3) not null,
    status varchar(20) not null
);

\copy operations (op_id, op_ts, op_type, src_card_id, dst_card_id, amount, currency, status) from '/docker-entrypoint-initdb.d/seeds/operations.csv' with (format CSV, HEADER TRUE);

select setval(pg_get_serial_sequence('operations', 'op_id'), COALESCE((SELECT max(op_id) from operations),0)+1, false);