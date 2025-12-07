-- Active: 1763582671572@@localhost@5437@dwh
drop table marts.client_balance_daily;
create table marts.client_balance_daily (
    client_id bigint,
    dt date,
    total_spent numeric(18,2),
    total_income numeric(18,2),
    trx_cnt bigint
)
distributed by (client_id);

TRUNCATE TABLE marts.client_balance_daily;

INSERT INTO marts.client_balance_daily (
    client_id,
    dt,
    total_spent,
    total_income,
    trx_cnt
)
SELECT
    c.client_id,
    DATE(o.op_ts) AS dt,
    SUM(
        CASE WHEN c.card_id = o.src_card_id
             THEN o.amount ELSE 0 END
    ) AS total_spent,
    SUM(
        CASE WHEN c.card_id = o.dst_card_id
             THEN o.amount ELSE 0 END
    ) AS total_income,

    COUNT(*) AS trx_cnt
FROM dds.operations o
JOIN dds.cards c
  ON c.card_id IN (o.src_card_id, o.dst_card_id)
GROUP BY
    c.client_id,
    DATE(o.op_ts);

------------------
CREATE TABLE IF NOT EXISTS marts.client_transfers_graph (
    source_client_id BIGINT,
    target_client_id BIGINT,
    transfers_cnt    BIGINT,
    total_amount     NUMERIC(18,2),
    first_op_ts      TIMESTAMP,
    last_op_ts       TIMESTAMP,
    PRIMARY KEY (source_client_id, target_client_id)
)
DISTRIBUTED BY (source_client_id);

TRUNCATE TABLE marts.client_transfers_graph;

INSERT INTO marts.client_transfers_graph (
    source_client_id,
    target_client_id,
    transfers_cnt,
    total_amount,
    first_op_ts,
    last_op_ts
)
SELECT
    c_src.client_id as source_client_id,
    c_dst.client_id as target_client_id,
    COUNT(*) as transfers_cnt,
    SUM(o.amount) as total_amount,
    MIN(o.op_ts) as first_op_ts,
    MAX(o.op_ts) as last_op_ts
FROM dds.operations o
JOIN dds.cards c_src
  ON c_src.card_id = o.src_card_id
JOIN dds.cards c_dst
  ON c_dst.card_id = o.dst_card_id
WHERE c_src.client_id <> c_dst.client_id
GROUP BY c_src.client_id, c_dst.client_id;

TRUNCATE Table marts.client_net_rolling;

create Table if NOT exists marts.client_net_rolling (
    client_id BIGINT,
    dt date,
    daily_net_amount numeric(18,2),
    daily_txn_cnt bigint,
    net_7d_sum numeric(18,2),
    net_7d_avg numeric(18,2),
    day_rank_by_net INTEGER,
    day_percent_rank numeric(6,4),
    updated_at TIMESTAMP DEFAULT now()
)
distributed by (client_id);

WITH daily_ops as (
    SELECT
        c.client_id,
        DATE(o.op_ts) as dt,
        SUM(
            CASE
                when o.src_card_id = c.card_id then -o.amount
                when o.dst_card_id = c.card_id then  o.amount
                ELSE 0
            END
        ) as daily_net_amount,
        COUNT(*) as daily_txn_cnt
    FROM dds.operations o
    JOIN dds.cards c on o.src_card_id = c.card_id or o.dst_card_id = c.card_id
    GROUP BY c.client_id, DATE(o.op_ts)
),
with_windows as (
    SELECT
        client_id,
        dt,
        daily_net_amount,
        daily_txn_cnt,
        SUM(daily_net_amount) OVER (PARTITION BY client_id ORDER BY dt ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) as net_7d_sum,
        AVG(daily_net_amount) OVER (PARTITION BY client_id ORDER BY dt ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) as net_7d_avg,
        RANK() OVER (PARTITION BY dt ORDER BY daily_net_amount DESC) as day_rank_by_net,
        PERCENT_RANK() OVER (PARTITION BY dt ORDER BY daily_net_amount DESC) as day_percent_rank
    FROM daily_ops
)
INSERT INTO marts.client_net_rolling (
    client_id,
    dt,
    daily_net_amount,
    daily_txn_cnt,
    net_7d_sum,
    net_7d_avg,
    day_rank_by_net,
    day_percent_rank,
    updated_at
)
SELECT
    client_id,
    dt,
    daily_net_amount,
    daily_txn_cnt,
    net_7d_sum,
    net_7d_avg,
    day_rank_by_net,
    day_percent_rank,
    NOW()
FROM with_windows;
explain
INSERT INTO marts.client_balance_daily (
    client_id,
    dt,
    total_spent,
    total_income,
    trx_cnt
)
SELECT
    c.client_id,
    DATE(o.op_ts) AS dt,
    SUM(
        CASE WHEN c.card_id = o.src_card_id
             THEN o.amount ELSE 0 END
    ) AS total_spent,
    SUM(
        CASE WHEN c.card_id = o.dst_card_id
             THEN o.amount ELSE 0 END
    ) AS total_income,

    COUNT(*) AS trx_cnt
FROM dds.operations o
JOIN dds.cards c
  ON c.card_id IN (o.src_card_id, o.dst_card_id)
GROUP BY
    c.client_id,
    DATE(o.op_ts);