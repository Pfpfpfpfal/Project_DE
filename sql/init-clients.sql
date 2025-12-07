create table if not exists clients (
    client_id bigserial PRIMARY key,
    full_name text not null,
    email text,
    phone text,
    created_at TIMESTAMP
);

\copy clients (client_id, full_name, email, phone, created_at) from '/docker-entrypoint-initdb.d/seeds/clients.csv' with (format CSV, HEADER TRUE);

select setval(pg_get_serial_sequence('clients', 'client_id'), COALESCE((SELECT max(client_id) from clients),0)+1, false);