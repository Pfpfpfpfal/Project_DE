create table if not exists cards (
    card_id bigserial PRIMARY key,
    client_id BIGINT not null,
    card_number varchar(16) not null,
    card_type varchar(16) not null,
    currency VARCHAR(3) not null,
    is_active boolean not null,
    created_at TIMESTAMP not null
);

\copy cards (card_id, client_id, card_number, card_type, currency, is_active, created_at) from '/docker-entrypoint-initdb.d/seeds/cards.csv' with (format CSV, HEADER TRUE);

select setval(pg_get_serial_sequence('cards', 'card_id'), COALESCE((SELECT max(card_id) from cards),0)+1, false);