create table if not exists card_transactions (
    tx_id bigserial primary key,
    op_id BIGINT not null,
    card_id BIGINT not null,
    entry_type varchar(10) not null,
    amount numeric(14,2) not null,
    currency VARCHAR(3) not null,
    tx_ts TIMESTAMP not null
);

\copy card_transactions (tx_id, op_id, card_id, entry_type, amount, currency, tx_ts) from '/docker-entrypoint-initdb.d/seeds/card_transactions.csv' with (format CSV, HEADER TRUE);

select setval(pg_get_serial_sequence('card_transactions', 'tx_id'), COALESCE((SELECT max(tx_id) from card_transactions),0)+1, false);