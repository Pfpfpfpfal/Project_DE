MERGE INTO iceberg.ods.cards t
USING (
    WITH last_events as (
        SELECT
            (after).card_id as card_id,
            (after).client_id as client_id,
            (after).card_number as card_number,
            (after).card_type as card_type,
            (after).currency as currency,
            (after).is_active as is_active,
            (after).created_at as created_at,
            ts_ms,
            row_number() OVER (
                PARTITION BY (after).card_id
                ORDER BY ts_ms DESC
            ) as rn,
            op
        FROM iceberg.raw.cards_raw
        WHERE after IS NOT NULL
    ),
    latest_alive as (
        SELECT *
        FROM last_events
        WHERE rn = 1
          AND op <> 'd'
    )
    SELECT
        card_id,
        client_id,
        card_number,
        card_type,
        currency,
        is_active,
        created_at,
        from_unixtime(ts_ms / 1000.0) as updated_at
    FROM latest_alive
) s
ON (t.card_id = s.card_id)
WHEN MATCHED THEN UPDATE SET
    client_id = s.client_id,
    card_number = s.card_number,
    card_type = s.card_type,
    currency = s.currency,
    is_active = s.is_active,
    created_at = s.created_at,
    updated_at = s.updated_at
WHEN NOT MATCHED THEN INSERT (
    card_id,
    client_id,
    card_number,
    card_type,
    currency,
    is_active,
    created_at,
    updated_at
) VALUES (
    s.card_id,
    s.client_id,
    s.card_number,
    s.card_type,
    s.currency,
    s.is_active,
    s.created_at,
    s.updated_at
)