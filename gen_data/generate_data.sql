-- Active: 1762949733751@@localhost@5436@postgres
-- Active: 1762326454858@@127.0.0.1@5433@postgres@publicgresgresgres@public
create SEQUENCE if not exists card_per_seq;
INSERT into clients (full_name, email, phone)
SELECT
    'Client ' || g,
    'client' || g || '@example.ru',
    '+7' || lpad(g::text, 10, '0')
from generate_series(1, 1000) as g;

insert into cards (client_id, card_number, card_type, currency, is_active)
SELECT
    c.client_id,
    ('4000' || lpad(nextval('card_per_seq')::text, 12, '0'))::varchar(16) as card_number,
    (array['mir', 'visa', 'mc'])[1 + floor(random()*3)::int] as card_type,
    (array['RUB'])[1 + floor(random()*1)::int] as currency,
    true
from clients c
cross join lateral generate_series(1, 1 + (random()*1)::int) as k;

with src as (
  SELECT row_number() over () rn, card_id, currency
  from cards where is_active
  order by random()
  LIMIT 10000
),
dst as (
  SELECT row_number() over () rn, card_id
  from cards where is_active
  ORDER BY random()
  LIMIT 10000
),
pairs as (
  SELECT
    s.card_id as src_card_id,
    case when d.card_id = s.card_id then (SELECT c2.card_id from cards c2 where c2.is_active and c2.card_id <> s.card_id ORDER BY random() LIMIT 1)
         else d.card_id
    end as dst_card_id,
    s.currency
  from src s
  join dst d USING (rn)
)
insert into operations (op_ts, op_type, src_card_id, dst_card_id, amount, currency, status)
SELECT
  now() - (random() * interval '30 days') as op_ts,
  'card2card' as op_type,
  p.src_card_id,
  p.dst_card_id,
  round((1 + random()*49999)::numeric / 100.0, 2) as amount,
  p.currency,
  case when random() < 0.9 then 'completed' else 'declined' end as status
from pairs p;

with m as (
  SELECT o.op_id, o.op_ts, o.src_card_id, o.dst_card_id, o.amount, o.currency
  from operations o
  left join lateral (SELECT 1 from card_transactions t where t.op_id = o.op_id LIMIT 1) t on true
  where o.status = 'completed' and t is null
)
insert into card_transactions (op_id, card_id, entry_type, amount, currency, tx_ts)
SELECT op_id, src_card_id, 'credit', amount, currency, op_ts from m
union all
SELECT op_id, dst_card_id, 'debit',  amount, currency, op_ts from m;