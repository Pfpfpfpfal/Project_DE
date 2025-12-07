FROM confluentinc/cp-kafka-connect-base:latest

USER root
RUN microdnf install -y unzip tar gzip && microdnf clean all

WORKDIR /usr/share/confluent-hub-components

COPY confluentinc-kafka-connect-jdbc-10.8.4.zip ./
COPY debezium-connector-postgres-3.3.0.Final-plugin.tar.gz ./
COPY debezium-connector-sqlserver-3.3.0.Final-plugin.tar.gz ./
COPY debezium-connector-oracle-3.3.0.Final-plugin.tar.gz ./

RUN mkdir -p /usr/share/java/kafka-connect-jars && \
    unzip -q confluentinc-kafka-connect-jdbc-10.8.4.zip -d /usr/share/java/kafka-connect-jdbc && \
    tar -xzf debezium-connector-postgres-3.3.0.Final-plugin.tar.gz -C /usr/share/java/ && \
    tar -xzf debezium-connector-sqlserver-3.3.0.Final-plugin.tar.gz -C /usr/share/java/ && \
    tar -xzf debezium-connector-oracle-3.3.0.Final-plugin.tar.gz -C /usr/share/java/ && \
    rm -f *.zip *.tar.gz

ENV CONNECT_PLUGIN_PATH="/usr/share/java,/usr/share/java/kafka-connect-jars,/usr/share/confluent-hub-components"

EXPOSE 8083

USER appuser