#!/usr/bin/env bash
# Static regression checks. Does not start containers or alter an .env file.
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

render() {
  env LOG_RETENTION=720h TRACE_RETENTION=720h METRIC_RETENTION=720h \
    LISTEN_ADDRESS=0.0.0.0 OTLP_GRPC_PORT=4317 OTLP_HTTP_PORT=4318 \
    GRAFANA_PORT=3000 OTEL_QUEUE_BYTES=16777216 \
    OTEL_RETRY_MAX_ELAPSED_TIME=60s "$@" \
    docker compose --env-file /dev/null -f "$root/compose.yaml" config --format json
}

config=$(render)
jq -e '
  (.services | keys) == ["collector", "grafana", "loki", "prometheus", "tempo"] and
  (.volumes | length) == 4 and
  ([.services | to_entries[] | select(.value.ports | length > 0) | .key]
    == ["collector", "grafana"]) and
  ([.services.collector.ports[].published] == ["4317", "4318"]) and
  (.services.grafana.ports[0].published == "3000") and
  (.services.collector.volumes | length == 0) and
  (.services.grafana.environment.GF_AUTH_ANONYMOUS_ENABLED == "true") and
  (.services.grafana.environment.GF_AUTH_ANONYMOUS_ORG_ROLE == "Viewer") and
  (.services.grafana.environment.GF_AUTH_DISABLE_LOGIN_FORM == "true") and
  (.services.grafana.environment.GF_SECURITY_DISABLE_INITIAL_ADMIN_CREATION == "true") and
  (all(.services[].image; test(":[0-9v][0-9.]+$"))) and
  (all(.services.loki, .services.tempo, .services.prometheus, .services.grafana;
    any(.volumes[]; .type == "volume")))
' <<< "$config" >/dev/null

jq -e '
  (.configs.loki.content | contains("retention_period: 720h")) and
  (.configs.loki.content | contains("retention_enabled: true")) and
  (.configs.tempo.content | contains("block_retention: 720h")) and
  (.services.prometheus.command | index("--storage.tsdb.retention.time=720h")) and
  (.services.prometheus.command | index("--web.enable-otlp-receiver")) and
  (.configs.collector.content | contains("sizer: bytes")) and
  (.configs.collector.content | contains("queue_size: 16777216")) and
  (.configs.collector.content | contains("max_elapsed_time: 60s")) and
  (.configs.collector.content | contains("storage:") | not) and
  (.configs.prometheus.content | contains("scrape_configs: []"))
' <<< "$config" >/dev/null

config=$(render LOG_RETENTION=168h)
jq -e '
  (.configs.loki.content | contains("retention_period: 168h")) and
  (.configs.tempo.content | contains("block_retention: 720h")) and
  (.services.prometheus.command | index("--storage.tsdb.retention.time=720h"))
' <<< "$config" >/dev/null

config=$(render TRACE_RETENTION=336h)
jq -e '
  (.configs.loki.content | contains("retention_period: 720h")) and
  (.configs.tempo.content | contains("block_retention: 336h")) and
  (.services.prometheus.command | index("--storage.tsdb.retention.time=720h"))
' <<< "$config" >/dev/null

config=$(render METRIC_RETENTION=2160h)
jq -e '
  (.configs.loki.content | contains("retention_period: 720h")) and
  (.configs.tempo.content | contains("block_retention: 720h")) and
  (.services.prometheus.command | index("--storage.tsdb.retention.time=2160h"))
' <<< "$config" >/dev/null

config=$(render LISTEN_ADDRESS=127.0.0.1 GRAFANA_PORT=13000 \
  OTLP_GRPC_PORT=14317 OTLP_HTTP_PORT=14318 \
  OTEL_QUEUE_BYTES=4096 OTEL_RETRY_MAX_ELAPSED_TIME=5s)
jq -e '
  (all(.services[].ports[]?; .host_ip == "127.0.0.1")) and
  ([.services.collector.ports[].published] == ["14317", "14318"]) and
  (.services.grafana.ports[0].published == "13000") and
  (.configs.collector.content | contains("queue_size: 4096")) and
  (.configs.collector.content | contains("max_elapsed_time: 5s"))
' <<< "$config" >/dev/null

echo "PASS: services, isolation, volumes, anonymous access, retention and queue overrides"
