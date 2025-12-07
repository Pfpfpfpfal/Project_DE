MERGE INTO iceberg.ods.operations t
USING (
    WITH last_events as (
        SELECT
            (after).op_id as op_id,
            (after).op_ts as op_ts,
            (after).op_type as op_type,
            (after).src_card_id as src_card_id,
            (after).dst_card_id as dst_card_id,
            (after).amount as amount,
            (after).currency as currency,
            (after).status as status,
            ts_ms,
            row_number() OVER (
                PARTITION BY (after).op_id
                ORDER BY ts_ms DESC
            ) as rn,
            op
        FROM iceberg.raw.operations_raw
        WHERE after IS NOT NULL
    ),
    latest_alive as (
        SELECT *
        FROM last_events
        WHERE rn = 1
          AND op <> 'd'
    )
    SELECT
        op_id,
        op_ts,
        op_type,
        src_card_id,
        dst_card_id,
        amount,
        currency,
        status,
        from_unixtime(ts_ms / 1000.0) as updated_at
    FROM latest_alive
) s
ON (t.op_id = s.op_id)
WHEN MATCHED THEN UPDATE SET
    op_ts       = s.op_ts,
    op_type     = s.op_type,
    src_card_id = s.src_card_id,
    dst_card_id = s.dst_card_id,
    amount      = s.amount,
    currency    = s.currency,
    status      = s.status,
    updated_at  = s.updated_at
WHEN NOT MATCHED THEN INSERT (
    op_id,
    op_ts,
    op_type,
    src_card_id,
    dst_card_id,
    amount,
    currency,
    status,
    updated_at
) VALUES (
    s.op_id,
    s.op_ts,
    s.op_type,
    s.src_card_id,
    s.dst_card_id,
    s.amount,
    s.currency,
    s.status,
    s.updated_at
)