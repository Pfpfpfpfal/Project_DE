# Инициализация общей сети
Инициализация сети, в которой все сервисы будут общаться между собой
```bash
docker network create de-net || true
```
# Создание image
Создание custom-образа для сервисов
- Создание образа kafka connect
```bash
docker build kafka-dev:1.0.0 .
```

- Создание образа Airflow
```bash
docker build airflow_dev .
```
# Запуск Cluster
## Postgres
- Кластер postgres
```bash
docker compose -f compose-postgres.yml up -d 
```
## Data lake
```bash
docker compose -f compose-lake.yml up -d
```
## Trino
```bash
docker compose -f compose-trino.yml up -d
```

- Инициализировать схемы для базы *Iceberg*
`Project_DE/trino/scripts/row_ods.sql`
## Kafka
- Kafka connect cluster
```bash
docker compose -f compose-kafka.yml up -d 
```
## Airflow
- Запуск Airflow cluster
```bash
docker compose -f compose-airflow.yml up airflow-init -d
```
	Завершится с командой 0, иначе ошибка

```bash
docker compose -f compose-airflow.yml up webserver scheduler -d
```
## Greenplum
```bash
docker compose -f compose-greenplum.yml up -d
```
- Инициализация бд в `Project_DE/greenplum/init.sql`

Запуск коннектора
- Права на запуск соединения
```bash
chmod +x setup_connector.sh
```
- Запуск соединения
```bash
./setup_connector.sh
```
# Полезные команды
- Брать данные после генерации из таблиц в csv
```bash
docker compose -f compose-postgres.yml exec postgres-data bash -lc "psql -U postgres -d postgres -c \"\\copy public.clients to stdout with csv header\"" > ./seeds/clients.csv
```

- Просмотр коннекторов
```bash
curl -s http://localhost:18083/connectors | jq
```

# Файлы

ya_disk -> p_de