from airflow.decorators import dag
from airflow.providers.postgres.operators.postgres import PostgresOperator
from airflow.utils.dates import days_ago


DEFAULT_ARGS = {
    "owner": "data-eng",
    "retries": 0,
    "depends_on_past": False,
}

schema_sql= """
create schema if not exists dds;
create schema if not exists marts;
"""

create_dds_clients="""
create table if not exists dds.clients (
    client_id bigint primary key,
    full_name text,
    email text,
    phone text,
    created_at timestamp,
    updated_at timestamp
)
with (
    appendonly=true,
    orientation=column,
    compresstype=zstd,
    compresslevel=5
)
distributed by (client_id);

create index if not exists idx_dds_clients_email on dds.clients(email);
"""

create_dds_cards="""
create table if not exists dds.cards (
    card_id bigint primary key,
    client_id bigint,
    card_number text,
    card_type text,
    currency text,
    is_active boolean,
    created_at timestamp,
    updated_at timestamp
)
with (
    appendonly=true,
    orientation=column,
    compresstype=zstd,
    compresslevel=5
)
distributed by (card_id);

create index if not exists idx_dds_cards_client_id on dds.cards(client_id);
create index if not exists idx_dds_cards_card_number on dds.cards(card_number);
"""

create_dds_operations="""
create table if not exists dds.operations (
    op_id bigint,
    op_ts TIMESTAMP,
    op_type text,
    src_card_id BIGINT,
    dst_card_id BIGINT,
    amount numeric(18,2),
    currency text,
    status text,
    updated_at timestamp,
    primary key (op_id, op_ts)
)
with (
    appendonly=true,
    orientation=column,
    compresstype=zstd,
    compresslevel=5
)
distributed by (op_id)
partition by range (op_ts)
(
    start (date '2025-01-01') inclusive
    end (date '2026-01-01') exclusive
    every (interval '1 month')
);

create index if not exists idx_dds_operations_src_card on dds.operations(src_card_id);
create index if not exists idx_dds_operations_dst_card on dds.operations(dst_card_id);
create index if not exists idx_dds_operations_op_ts on dds.operations(op_ts);
"""

create_dds_card_transactions="""
create table if not exists dds.card_transactions (
    tx_id bigint,
    op_id BIGINT,
    card_id BIGINT,
    entry_type text,
    amount numeric(18,2),
    currency text,
    tx_ts TIMESTAMP,
    updated_at timestamp,
    primary key (tx_id, tx_ts)
)
with (
    appendonly=true,
    orientation=column,
    compresstype=zstd,
    compresslevel=5
)
distributed by (tx_id)
partition by range (tx_ts)
(
    start (date'2025-01-01') inclusive
    end (date'2026-01-01') exclusive
    every (interval '1 month')
);

create index if not exists idx_dds_card_tx_op_id on dds.card_transactions(op_id);
create index if not exists idx_dds_card_tx_card_id on dds.card_transactions(card_id);
"""

create_mart_client_balance="""
create table if not exists marts.client_balance_daily (
    client_id bigint,
    dt date,
    total_spent numeric(18,2),
    total_income numeric(18,2),
    trx_cnt bigint
)
with (
    appendonly=true,
    orientation=column,
    compresstype=zstd,
    compresslevel=5
)
distributed by (client_id)
partition by range (dt)
(
    start (date'2025-01-01') inclusive
    end (date'2026-01-01') exclusive
    every (interval '1 month')
);

create index if not exists idx_marts_client_balance_client_id on marts.client_balance_daily(client_id, dt);
"""

create_mart_client_transfer="""
CREATE TABLE IF NOT EXISTS marts.client_transfers_graph (
    source_client_id BIGINT,
    target_client_id BIGINT,
    transfers_cnt BIGINT,
    total_amount NUMERIC(18,2),
    first_op_ts TIMESTAMP,
    last_op_ts TIMESTAMP,
    PRIMARY KEY (source_client_id, target_client_id)
)
with (
    appendonly=true,
    orientation=column,
    compresstype=zstd,
    compresslevel=5
)
distributed by (source_client_id);

create index if not exists idx_marts_transfer_target on marts.client_transfers_graph(target_client_id);
"""

create_mart_client_rolling="""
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
with (
    appendonly=true,
    orientation=column,
    compresstype=zstd,
    compresslevel=5
)
distributed by (client_id)
partition by range (dt)
(
    start (date'2025-01-01') inclusive
    end (date'2026-01-01') exclusive
    every (interval '1 month')
);

create index if not exists idx_marts_net_rolling_client_dt on marts.client_net_rolling(client_id, dt);
"""

@dag(
    dag_id = "init_greenplum_dag",
    default_args=DEFAULT_ARGS,
    start_date = days_ago(1),
    schedule=None,
    catchup = False,
    tags = ["dwh", "greenplum"],
)
def init_greenplum_dwh():
    create_schema=PostgresOperator(
        task_id = "crate_schema",
        postgres_conn_id="greenplum_dwh",
        sql=schema_sql,
    )

    create_clients=PostgresOperator(
        task_id = "crate_clients",
        postgres_conn_id="greenplum_dwh",
        sql=create_dds_clients,
    )

    create_cards=PostgresOperator(
        task_id = "crate_cards",
        postgres_conn_id="greenplum_dwh",
        sql=create_dds_cards,
    )

    create_operations=PostgresOperator(
        task_id = "crate_operations",
        postgres_conn_id="greenplum_dwh",
        sql=create_dds_operations,
    )

    create_card_transactions=PostgresOperator(
        task_id = "crate_card_transactions",
        postgres_conn_id="greenplum_dwh",
        sql=create_dds_card_transactions,
    )

    create_mart_c_b=PostgresOperator(
        task_id = "create_mart_cb",
        postgres_conn_id="greenplum_dwh",
        sql=create_mart_client_balance,
    )

    create_mart_c_t=PostgresOperator(
        task_id = "create_mart_ct",
        postgres_conn_id="greenplum_dwh",
        sql=create_mart_client_transfer,
    )
    
    create_mart_c_r=PostgresOperator(
        task_id = "create_mart_cr",
        postgres_conn_id = "greenplum_dwh",
        sql=create_mart_client_rolling,
    )

    create_schema >> [
        create_clients,
        create_cards,
        create_operations,
        create_card_transactions,
        create_mart_c_b,
        create_mart_c_t,
        create_mart_c_r
    ]

init_greenplum_dwh()