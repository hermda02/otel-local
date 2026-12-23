#!/usr/bin/env bash
# Submit identifiable OTLP/HTTP signals and query them through anonymous Grafana.
# Does not create/delete containers or volumes. Requires a running deployment.
set -euo pipefail

host=${1:-127.0.0.1}
otlp="http://${host}:${OTLP_HTTP_PORT:-4318}"
grafana="http://${host}:${GRAFANA_PORT:-3000}"
run="$(date +%s)-$$"
service="otel-smoke-${run}"
trace_id=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
span_id=$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')
start=$(date +%s%N)
end=$((start + 1000000))
resource=$(jq -nc --arg name "$service" \
  '{attributes: [{key: "service.name", value: {stringValue: $name}}]}')

if [[ ${SMOKE_VERIFY_ONLY:-false} == true ]]; then
  : "${SMOKE_STATE_FILE:?Set SMOKE_STATE_FILE for verification without resubmission}"
  service=$(jq -er '.service' "$SMOKE_STATE_FILE")
  trace_id=$(jq -er '.trace_id' "$SMOKE_STATE_FILE")
fi

post() {
  local signal=$1 payload=$2 response
  response=$(curl --fail-with-body --silent --show-error --max-time 15 \
    -H 'Content-Type: application/json' --data-binary "$payload" "$otlp/v1/$signal")
  jq -e '
    ((.partialSuccess.rejectedLogRecords // 0) | tonumber) == 0 and
    ((.partialSuccess.rejectedSpans // 0) | tonumber) == 0 and
    ((.partialSuccess.rejectedDataPoints // 0) | tonumber) == 0
  ' <<< "$response" >/dev/null
}

send_signals() {
  post logs "$(jq -nc --argjson resource "$resource" --arg now "$start" \
  --arg body "$service" '{
    resourceLogs: [{
      resource: $resource,
      scopeLogs: [{
        scope: {name: "otel-smoke"},
        logRecords: [{
          timeUnixNano: $now, severityText: "INFO", body: {stringValue: $body}
        }]
      }]
    }]
  }')"

  post traces "$(jq -nc --argjson resource "$resource" --arg start "$start" \
  --arg end "$end" --arg trace "$trace_id" --arg span "$span_id" '{
    resourceSpans: [{
      resource: $resource,
      scopeSpans: [{
        scope: {name: "otel-smoke"},
        spans: [{
          traceId: $trace, spanId: $span, name: "otel-smoke-span",
          kind: 2, startTimeUnixNano: $start, endTimeUnixNano: $end
        }]
      }]
    }]
  }')"

  post metrics "$(jq -nc --argjson resource "$resource" --arg now "$start" '{
    resourceMetrics: [{
      resource: $resource,
      scopeMetrics: [{
        scope: {name: "otel-smoke"},
        metrics: [{
          name: "otel.smoke.value",
          gauge: {dataPoints: [{timeUnixNano: $now, asDouble: 42}]}
        }]
      }]
    }]
  }')"
}

if [[ ${SMOKE_VERIFY_ONLY:-false} != true ]]; then
  send_signals
  if [[ -n ${SMOKE_STATE_FILE:-} ]]; then
    jq -nc --arg service "$service" --arg trace_id "$trace_id" \
      '{service: $service, trace_id: $trace_id}' > "$SMOKE_STATE_FILE"
  fi
fi

# Allow asynchronous batching and backend indexing to complete.
verify_log() {
  curl --fail --silent --show-error --max-time 5 --get \
    "$grafana/api/datasources/proxy/uid/loki/loki/api/v1/query_range" \
    --data-urlencode "query={service_name=\"$service\"}" |
    jq -e --arg body "$service" 'any(.data.result[]?.values[]?; .[1] == $body)' >/dev/null
}

verify_trace() {
  curl --fail --silent --show-error --max-time 5 \
    "$grafana/api/datasources/proxy/uid/tempo/api/traces/$trace_id" |
    jq -e '.. | objects | select(.name? == "otel-smoke-span")' >/dev/null
}

verify_metric() {
  curl --fail --silent --show-error --max-time 5 --get \
    "$grafana/api/datasources/proxy/uid/prometheus/api/v1/query" \
    --data-urlencode "query=last_over_time(otel_smoke_value{service_name=\"$service\"}[1h])" |
    jq -e 'any(.data.result[]?; .value[1] == "42")' >/dev/null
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
    echo "FAIL: $signal not queryable through anonymous Grafana" >&2
    "verify_$signal"
    exit 1
  fi
  echo "PASS: OTLP/HTTP $signal queryable through anonymous Grafana"
done

echo "service.name=$service trace_id=$trace_id"
