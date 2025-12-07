create table if not exists clients (
    client_id bigserial PRIMARY key,
    full_name text not null,
    email text,
    phone text,
    created_at TIMESTAMP not null DEFAULT now()
);

create table if not exists cards (
    card_id bigserial PRIMARY key,
    client_id BIGINT not null REFERENCES clients(client_id),
    card_number varchar(16) not null unique,
    card_type varchar(16) not null,
    currency VARCHAR(3) not null DEFAULT 'RUB',
    is_active boolean not null DEFAULT true,
    created_at TIMESTAMP not null DEFAULT now()
);

CREATE table if not exists operations (
    op_id SERIAL PRIMARY KEY,
    op_ts TIMESTAMP not null,
    op_type VARCHAR(20) NOT NULL,
    src_card_id BIGINT REFERENCES cards(card_id),
    dst_card_id BIGINT REFERENCES cards(card_id),
    amount numeric(14,2) not null,
    currency VARCHAR(3) not null DEFAULT 'RUB',
    status varchar(20) not null DEFAULT 'comleted'
);

create table if not exists card_transactions (
    tx_id bigserial primary key,
    op_id BIGINT not null REFERENCES operations(op_id),
    card_id BIGINT not null REFERENCES cards(card_id),
    entry_type varchar(10) not null,
    amount numeric(14,2) not null,
    currency VARCHAR(3) not null,
    tx_ts TIMESTAMP not null
);