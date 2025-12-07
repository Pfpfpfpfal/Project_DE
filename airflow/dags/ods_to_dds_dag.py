from airflow.decorators import dag
from airflow.providers.postgres.operators.postgres import PostgresOperator
from airflow.providers.trino.operators.trino import TrinoOperator
from airflow.utils.dates import days_ago

DEFAULT_ARGS = {
    "owner": "data-eng",
    "retries": 0,
    "depends_on_past": False,
}

truncate_dds_operations="""
truncate table dds.operations;
"""

insert_dds_operations="""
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
from iceberg.ods.operations
"""

truncate_dds_card_transactions="""
truncate table dds.card_transactions;
"""

insert_dds_card_transactions="""
insert into greenplum.dds.card_transactions (
    tx_id,
    op_id,
    card_id,
    entry_type,
    amount,
    currency,
    tx_ts,
    updated_at
)
select 
    tx_id,
    op_id,
    card_id,
    entry_type,
    amount,
    currency,
    tx_ts,
    updated_at
from iceberg.ods.card_transactions
"""

truncate_dds_cards="""
truncate table dds.cards;
"""

insert_dds_cards="""
insert into greenplum.dds.cards (
    card_id,
    client_id,
    card_number,
    card_type,
    currency,
    is_active,
    created_at,
    updated_at
)
select 
    card_id,
    client_id,
    card_number,
    card_type,
    currency,
    is_active,
    created_at,
    updated_at
from iceberg.ods.cards
"""

truncate_dds_clients="""
truncate table dds.clients;
"""

insert_dds_clients="""
insert into greenplum.dds.clients (
    client_id,
    full_name,
    email,
    phone,
    created_at,
    updated_at
)
select 
    client_id,
    full_name,
    email,
    phone,
    created_at,
    updated_at
from iceberg.ods.clients
"""

@dag(
    dag_id = "ods_to_dds",
    default_args=DEFAULT_ARGS,
    start_date = days_ago(1),
    schedule="2 * * * *",
    catchup = False,
    tags = ["dwh", "dl", "ods", "dds"],
)
def ods_to_dds():

    truncate_operations = PostgresOperator(
        task_id = "truncate_operations",
        postgres_conn_id="greenplum_dwh",
        sql=truncate_dds_operations,
    )

    load_operations = TrinoOperator(
        task_id = "load_operations",
        trino_conn_id="trino-iceberg",
        sql=insert_dds_operations,
    )

    truncate_card_transactions = PostgresOperator(
        task_id = "truncate_card_transactions",
        postgres_conn_id="greenplum_dwh",
        sql=truncate_dds_card_transactions,
    )

    load_card_transactions = TrinoOperator(
        task_id = "load_card_operations",
        trino_conn_id="trino-iceberg",
        sql=insert_dds_card_transactions,
    )

    truncate_cards = PostgresOperator(
        task_id = "truncate_cards",
        postgres_conn_id="greenplum_dwh",
        sql=truncate_dds_cards,
    )

    load_cards = TrinoOperator(
        task_id = "load_cards",
        trino_conn_id="trino-iceberg",
        sql=insert_dds_cards,
    )

    truncate_clients = PostgresOperator(
        task_id = "truncate_clients",
        postgres_conn_id="greenplum_dwh",
        sql=truncate_dds_clients,
    )

    load_clients = TrinoOperator(
        task_id = "load_clients",
        trino_conn_id="trino-iceberg",
        sql=insert_dds_clients,
    )

    truncate_operations >> load_operations
    truncate_card_transactions >> load_card_transactions
    truncate_cards >> load_cards
    truncate_clients >> load_clients

ods_to_dds()