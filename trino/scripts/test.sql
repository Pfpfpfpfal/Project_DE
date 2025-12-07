-- Active: 1762960568020@@127.0.0.1@3306@iceberg

-- test
CREATE SCHEMA IF NOT EXISTS iceberg.climate;

CREATE TABLE IF NOT EXISTS iceberg.climate.weather (
  station VARCHAR,
  dt TIMESTAMP,
  temp DOUBLE
)
WITH (
  format = 'PARQUET',
  partitioning = ARRAY['dt']
);

INSERT INTO iceberg.climate.weather VALUES
('MSK', timestamp '2025-01-01 10:00:00', -3.5),
('MSK', timestamp '2025-01-01 11:00:00', -3.0),
('MSK', timestamp '2025-01-01 12:00:00', -2.8),
('SPB', timestamp '2025-01-01 10:00:00', -4.2),
('SPB', timestamp '2025-01-01 11:00:00', -3.9),
('SPB', timestamp '2025-01-01 12:00:00', -3.5),
('KZN', timestamp '2025-01-01 09:00:00', -6.1),
('KZN', timestamp '2025-01-01 10:00:00', -5.7),
('KZN', timestamp '2025-01-01 11:00:00', -5.2),
('KZN', timestamp '2025-01-01 12:00:00', -4.9);

SHOW SCHEMAS FROM iceberg;
SHOW TABLES FROM iceberg.climate;
DESCRIBE iceberg.climate.weather;


EXPLAIN
insert into greenplum.dds.operations (
    op_id,
    op_ts,
    op_type,
    src_card_id,
    dst_card_id,
    amount,
    currency,
    status,
    updated_at
)
select 
    op_id,
    op_ts,
    op_type,
    src_card_id,
    dst_card_id,
    amount,
    currency,
    status,
    updated_at
from iceberg.ods.operations;

-- первый запуск через create
-- последующие через insert
-- clients
--insert overwrite table iceberg.ods.clients
CREATE or replace table iceberg.ods.clients as
with last_events as (
    SELECT
        (after).client_id as client_id,
        (after).full_name as full_name,
        (after).email as email,
        (after).phone as phone,
        (after).created_at as created_at,
        ts_ms,
        row_number() OVER (PARTITION BY (after).client_id order by ts_ms desc) as rn,
        op
    from iceberg.raw.clients_raw
    where after is not null
),
latest_alive as (
    select *
    from last_events
    where rn = 1 and op <> 'd'
)
select
    client_id,
    full_name,
    email,
    phone,
    created_at,
    from_unixtime(ts_ms / 1000.0) as updated_at
from latest_alive;

--cards
CREATE or replace table iceberg.ods.cards as
with last_events as (
    SELECT
        (after).card_id as card_id,
        (after).client_id as client_id,
        (after).card_number as card_number,
        (after).card_type as card_type,
        (after).currency as currency,
        (after).is_active as is_active,
        (after).created_at as created_at,
        ts_ms,
        row_number() OVER (PARTITION BY (after).card_id order by ts_ms desc) as rn,
        op
    from iceberg.raw.cards_raw
    where after is not null
),
latest_alive as (
    select *
    from last_events
    where rn = 1 and op <> 'd'
)
select
    card_id,
    client_id,
    card_number,
    card_type,
    currency,
    is_active,
    created_at,
    from_unixtime(ts_ms / 1000.0) as updated_at
from latest_alive;

-- operations
CREATE or replace table iceberg.ods.cards as
with last_events as (
    SELECT
        (after).op_id as op_id,
        (after).op_ts as op_ts,
        (after).op_type as op_type,
        (after).src_card_id as src_card_id,
        (after).dst_card_id as dst_card_id,
        (after).amount  as amount,
        (after).currency as currency,
        (after).status as status,
        ts_ms,
        row_number() OVER (PARTITION BY (after).op_id order by ts_ms desc) as rn,
        op
    from iceberg.raw.operations_raw
    where after is not null
),
latest_alive as (
    select *
    from last_events
    where rn = 1 and op <> 'd'
)
select
    op_id,
    op_ts,
    op_type,
    src_card_id,
    dst_card_id,
    amount,
    currency,
    status,
    from_unixtime(ts_ms / 1000.0) as updated_at
from latest_alive;

-- card_transactions
CREATE or replace table iceberg.ods.card_transactions as
with last_events as (
    SELECT
        (after).tx_id as tx_id,
        (after).op_id as op_id,
        (after).card_id as card_id,
        (after).entry_type as entry_type,
        (after).amount  as amount,
        (after).currency  as currency,
        (after).tx_ts as tx_ts,
        ts_ms,
        row_number() OVER (PARTITION BY (after).tx_id order by ts_ms desc) as rn,
        op
    from iceberg.raw."card-transactions_raw"
    where after is not null
),
latest_alive as (
    select *
    from last_events
    where rn = 1 and op <> 'd'
)
select
    tx_id,
    op_id,
    card_id,
    entry_type,
    amount,
    currency,
    tx_ts,
    from_unixtime(ts_ms / 1000.0) as updated_at
from latest_alive;