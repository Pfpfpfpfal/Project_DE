from datetime import timedelta
from airflow.decorators import dag
from airflow.providers.trino.operators.trino import TrinoOperator
from airflow.utils.dates import days_ago

DEFAULT_ARGS = {
    "owner": "data-eng",
    "retries": 0,
    "retry_delay": timedelta(minutes=5),
}

# --------
# Create table
# --------
sql_create_clients="""
create table if not exists iceberg.ods.clients (
    client_id bigint,
    full_name varchar,
    email varchar,
    phone varchar,
    created_at timestamp,
    updated_at timestamp
)
with (
    format = 'PARQUET',
    format_version=2,
    partitioning = array['day(updated_at)']
)
"""

sql_create_cards="""
create table if not exists iceberg.ods.cards (
    card_id bigint,
    client_id bigint,
    card_number varchar,
    card_type varchar,
    currency varchar,
    is_active boolean,
    created_at timestamp,
    updated_at timestamp
)
with (
    format = 'PARQUET',
    partitioning = array['day(updated_at)']
)
"""

sql_create_operations="""
create table if not exists iceberg.ods.operations (
    op_id bigint,
    op_ts TIMESTAMP,
    op_type VARCHAR,
    src_card_id BIGINT,
    dst_card_id BIGINT,
    amount double,
    currency VARCHAR,
    status varchar,
    updated_at timestamp
)
with (
    format = 'PARQUET',
    partitioning = array['day(op_ts)']
)
"""

sql_create_card_transactions="""
create table if not exists iceberg.ods.card_transactions (
    tx_id bigint,
    op_id BIGINT,
    card_id BIGINT,
    entry_type varchar,
    amount double,
    currency VARCHAR,
    tx_ts TIMESTAMP,
    updated_at timestamp
)
with (
    format = 'PARQUET',
    format_version=2,
    partitioning = array['day(tx_ts)']
)
"""

@dag(
    dag_id = "ods_build_dag",
    description = "Raw to ODS",
    start_date = days_ago(1),
    schedule="0 * * * *",
    catchup = False,
    max_active_runs=1,
    default_args=DEFAULT_ARGS,
    tags = ["datalake", "ods"],
)
def ods_build_dag():

    # --------
    # Create
    # --------
    create_clients=TrinoOperator(
        task_id="create_clients",
        trino_conn_id = "trino-iceberg",
        sql=sql_create_clients,
    )

    create_cards=TrinoOperator(
        task_id="create_cards",
        trino_conn_id = "trino-iceberg",
        sql=sql_create_cards,
    )

    create_operations=TrinoOperator(
        task_id="create_operations",
        trino_conn_id = "trino-iceberg",
        sql=sql_create_operations,
    )

    create_card_transactions=TrinoOperator(
        task_id="create_card_transactions",
        trino_conn_id = "trino-iceberg",
        sql=sql_create_card_transactions,
    )

    # --------
    # Insert
    # --------

    ods_clients=TrinoOperator(
        task_id="ods_clients",
        trino_conn_id = "trino-iceberg",
        sql="sql/ods_clients.sql"
    )

    ods_cards=TrinoOperator(
        task_id="ods_cards",
        trino_conn_id = "trino-iceberg",
        sql="sql/ods_cards.sql"
    )

    ods_operations=TrinoOperator(
        task_id="ods_operations",
        trino_conn_id = "trino-iceberg",
        sql="sql/ods_operations.sql"
    )

    ods_card_transactions=TrinoOperator(
        task_id = "ods_card_transactions",
        trino_conn_id="trino-iceberg",
        sql="sql/ods_card_transactions.sql"
    )

    create_clients >> ods_clients
    create_cards >> ods_cards
    create_operations >> ods_operations
    create_card_transactions >> ods_card_transactions

dag = ods_build_dag()