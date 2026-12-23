#!/usr/bin/env bash
# Linux: use the version-pinned telemetry generator to verify plaintext gRPC.
# Does not alter the deployment or its volumes.
set -euo pipefail

host=${1:-127.0.0.1}
grafana="http://${host}:${GRAFANA_PORT:-3000}"
endpoint="${host}:${OTLP_GRPC_PORT:-4317}"
image=ghcr.io/open-telemetry/opentelemetry-collector-contrib/telemetrygen:v0.167.0
service=${SMOKE_SERVICE_NAME:-"otel-grpc-smoke-$(date +%s)-$$"}
if [[ ${SMOKE_VERIFY_ONLY:-false} == true ]]; then
  : "${SMOKE_SERVICE_NAME:?Set SMOKE_SERVICE_NAME for verification without resubmission}"
fi

generate() {
  local output
  if ! output=$(docker run --rm --network host "$image" "$@" \
    --service "$service" --otlp-endpoint "$endpoint" --otlp-insecure \
    --batch=false --rate=0 --timeout=10s 2>&1); then
    echo "$output" >&2
    return 1
  fi
}

if [[ ${SMOKE_VERIFY_ONLY:-false} != true ]]; then
  generate logs --logs=1 --body="$service"
  generate traces --traces=1
  generate metrics --metrics=1 --otlp-metric-name=otel.grpc.smoke.value
fi

verify_log() {
  curl --fail --silent --show-error --max-time 5 --get \
    "$grafana/api/datasources/proxy/uid/loki/loki/api/v1/query_range" \
    --data-urlencode "query={service_name=\"$service\"}" |
    jq -e --arg body "$service" 'any(.data.result[]?.values[]?; .[1] == $body)' >/dev/null
}

verify_trace() {
  local trace_id
  trace_id=$(curl --fail --silent --show-error --max-time 5 --get \
    "$grafana/api/datasources/proxy/uid/tempo/api/search" \
    --data-urlencode "q={resource.service.name=\"$service\"}" |
    jq -er '.traces[0].traceID')
  curl --fail --silent --show-error --max-time 5 \
    "$grafana/api/datasources/proxy/uid/tempo/api/traces/$trace_id" |
    jq -e --arg service "$service" \
      '.. | objects | select(.key? == "service.name" and .value.stringValue? == $service)' \
      >/dev/null
}

verify_metric() {
  curl --fail --silent --show-error --max-time 5 --get \
    "$grafana/api/datasources/proxy/uid/prometheus/api/v1/query" \
    --data-urlencode "query=otel_grpc_smoke_value{service_name=\"$service\"}" |
    jq -e 'any(.data.result[]?; .value[1] == "0")' >/dev/null
}

for signal in log trace metric; do
  found=false
  for ((attempt = 0; attempt < 60; attempt++)); do
    if "verify_$signal" 2>/dev/null; then
      found=true
      break
    fi
    sleep 2
  done
  if [[ $found != true ]]; then
    echo "FAIL: gRPC $signal not queryable through anonymous Grafana" >&2
    "verify_$signal"
    exit 1
  fi
  echo "PASS: OTLP/gRPC $signal queryable through anonymous Grafana"
done

echo "service.name=$service"
