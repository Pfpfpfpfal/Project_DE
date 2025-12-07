#!/usr/bin/env bash
set -euo pipefail

CONNECT_URL="http://localhost:18083"

upsert_connector () {
  local name="$1"
  local file="$2"

  echo "Upsert $name from $file"

  if curl -s -o /dev/null -w "%{http_code}" "$CONNECT_URL/connectors/$name" | grep -qE "200|409"; then
    curl -s -X PUT \
      -H "Content-Type: application/json" \
      --data @"$file" \
      "$CONNECT_URL/connectors/$name/config" | jq .
  else
    curl -s -X POST \
      -H "Content-Type: application/json" \
      --data @"$file" \
      "$CONNECT_URL/connectors" | jq .
  fi
}

upsert_connector pg-clients-cdc-source pg-src-clients.json
upsert_connector pg-cards-cdc-source pg-src-cards.json
upsert_connector pg-operations-cdc-source pg-src-operations.json
upsert_connector pg-card_transactions-cdc-source pg-src-card_transactions.json

upsert_connector clients-iceberg-sink iceberg-sink-clients.json
upsert_connector cards-iceberg-sink iceberg-sink-cards.json
upsert_connector operations-iceberg-sink iceberg-sink-operations.json
upsert_connector card-transactions-iceberg-sink iceberg-sink-card-transactions.json