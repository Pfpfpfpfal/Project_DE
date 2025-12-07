from airflow.decorators import dag
from airflow.providers.postgres.operators.postgres import PostgresOperator
from airflow.utils.dates import days_ago

DEFAULT_ARGS = {
    "owner": "data-eng",
    "retries": 0,
    "depends_on_past": False,
}

truncate_marts_balance_daily="""
TRUNCATE TABLE marts.client_balance_daily;
"""

insert_marts_balance_daily="""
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
"""

truncate_marts_transfer_graph = """
TRUNCATE TABLE marts.client_transfers_graph;
"""

insert_marts_transfer_graph="""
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
"""

truncate_marts_net_rolling="""
TRUNCATE Table marts.client_net_rolling;
"""

insert_marts_net_rolling="""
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
"""

@dag(
    dag_id = "dds_to_marts",
    default_args=DEFAULT_ARGS,
    start_date = days_ago(1),
    schedule="4 * * * *",
    catchup = False,
    tags = ["dwh", "dl", "dds", "marts"],
)
def dds_to_marts():
    truncate_balance_daily = PostgresOperator(
        task_id = "truncate_balance_daily",
        postgres_conn_id="greenplum_dwh",
        sql=truncate_marts_balance_daily,
    )

    load_balance_daily = PostgresOperator(
        task_id = "load_balance_daily",
        postgres_conn_id="greenplum_dwh",
        sql=insert_marts_balance_daily,
    )

    truncate_transfer_graph = PostgresOperator(
        task_id = "truncate_transfer_graph",
        postgres_conn_id="greenplum_dwh",
        sql=truncate_marts_transfer_graph,
    )

    load_transfer_graph = PostgresOperator(
        task_id = "load_transfer_graph",
        postgres_conn_id="greenplum_dwh",
        sql=insert_marts_transfer_graph,
    )

    truncate_net_rolling = PostgresOperator(
        task_id = "truncate_net_rolling",
        postgres_conn_id="greenplum_dwh",
        sql=truncate_marts_transfer_graph,
    )

    load_net_rolling = PostgresOperator(
        task_id = "load_net_rolling",
        postgres_conn_id="greenplum_dwh",
        sql=insert_marts_net_rolling,
    )

    truncate_balance_daily >> load_balance_daily
    truncate_transfer_graph >> load_transfer_graph
    truncate_net_rolling >> load_net_rolling

dds_to_marts()