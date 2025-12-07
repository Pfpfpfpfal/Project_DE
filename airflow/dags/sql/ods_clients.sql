MERGE INTO iceberg.ods.clients t
USING (
    WITH last_events as (
        SELECT
            (after).client_id as client_id,
            (after).full_name as full_name,
            (after).email as email,
            (after).phone as phone,
            (after).created_at as created_at,
            ts_ms,
            row_number() OVER (
                PARTITION BY (after).client_id
                ORDER BY ts_ms DESC
            ) as rn,
            op
        FROM iceberg.raw.clients_raw
        WHERE after IS NOT NULL
    ),
    latest_alive as (
        SELECT *
        FROM last_events
        WHERE rn = 1
          AND op <> 'd'
    )
    SELECT
        client_id,
        full_name,
        email,
        phone,
        created_at,
        from_unixtime(ts_ms / 1000.0) as updated_at
    FROM latest_alive
) s
ON (t.client_id = s.client_id)
WHEN MATCHED THEN UPDATE SET
    full_name = s.full_name,
    email = s.email,
    phone = s.phone,
    created_at = s.created_at,
    updated_at = s.updated_at
WHEN NOT MATCHED THEN INSERT (
    client_id,
    full_name,
    email,
    phone,
    created_at,
    updated_at
) VALUES (
    s.client_id,
    s.full_name,
    s.email,
    s.phone,
    s.created_at,
    s.updated_at
)