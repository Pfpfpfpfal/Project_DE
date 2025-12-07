MERGE INTO iceberg.ods.card_transactions t
USING (
    WITH last_events as (
        SELECT
            (after).tx_id as tx_id,
            (after).op_id as op_id,
            (after).card_id as card_id,
            (after).entry_type as entry_type,
            (after).amount as amount,
            (after).currency as currency,
            (after).tx_ts as tx_ts,
            ts_ms,
            row_number() OVER (
                PARTITION BY (after).tx_id
                ORDER BY ts_ms DESC
            ) as rn,
            op
        FROM iceberg.raw."card-transactions_raw"
        WHERE after IS NOT NULL
    ),
    latest_alive as (
        SELECT *
        FROM last_events
        WHERE rn = 1
          AND op <> 'd'
    )
    SELECT
        tx_id,
        op_id,
        card_id,
        entry_type,
        amount,
        currency,
        tx_ts,
        from_unixtime(ts_ms / 1000.0) as updated_at
    FROM latest_alive
) s
ON (t.tx_id = s.tx_id)
WHEN MATCHED THEN UPDATE SET
    op_id = s.op_id,
    card_id = s.card_id,
    entry_type = s.entry_type,
    amount = s.amount,
    currency = s.currency,
    tx_ts = s.tx_ts,
    updated_at = s.updated_at
WHEN NOT MATCHED THEN INSERT (
    tx_id,
    op_id,
    card_id,
    entry_type,
    amount,
    currency,
    tx_ts,
    updated_at
) VALUES (
    s.tx_id,
    s.op_id,
    s.card_id,
    s.entry_type,
    s.amount,
    s.currency,
    s.tx_ts,
    s.updated_at
)