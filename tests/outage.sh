#!/usr/bin/env bash
# Disruptive check for an explicitly selected DISPOSABLE Compose deployment.
# Stops each backend independently, sends a signal, and verifies retry/recovery.
set -euo pipefail

if [[ ${ALLOW_DISRUPTIVE_TESTS:-false} != true ]]; then
  echo "Refusing: set ALLOW_DISRUPTIVE_TESTS=true for a disposable test deployment." >&2
  exit 1
fi
: "${COMPOSE_PROJECT_NAME:?Select the Compose name of a disposable test project}"

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
host=${1:-127.0.0.1}
image=ghcr.io/open-telemetry/opentelemetry-collector-contrib/telemetrygen:v0.167.0
service="otel-outage-$(date +%s)-$$"
stopped=

compose() {
  docker compose -f "$root/compose.yaml" -p "$COMPOSE_PROJECT_NAME" "$@"
}

restore_backend() {
  if [[ -n $stopped ]]; then
    compose start "$stopped" >/dev/null || true
  fi
}
trap restore_backend EXIT

for pair in loki:logs tempo:traces prometheus:metrics; do
  backend=${pair%:*}
  signal=${pair#*:}
  since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  stopped=$backend
  compose stop --timeout 30 "$backend" >/dev/null

  extra=()
  if [[ $signal == logs ]]; then
    extra+=(--body="$service")
  elif [[ $signal == metrics ]]; then
    extra+=(--otlp-metric-name=otel.grpc.smoke.value)
  fi
  if ! output=$(docker run --rm --network host "$image" "$signal" \
    "--${signal}=1" --service="$service" --otlp-insecure \
    --otlp-endpoint="${host}:${OTLP_GRPC_PORT:-4317}" \
    --batch=false --rate=0 --timeout=10s "${extra[@]}" 2>&1); then
    echo "$output" >&2
    exit 1
  fi

  # Keep this simulated outage long enough for the 1s batching flush and retry.
  sleep 3
  logs=$(compose logs --since "$since" collector)
  if ! grep -F "otlp_http/$backend" <<< "$logs" | grep -qi 'retry'; then
    echo "FAIL: expected collector retry while $backend was unavailable" >&2
    echo "$logs" >&2
    exit 1
  fi
  compose start "$backend" >/dev/null
  stopped=
  echo "PASS: collector retries while $backend is unavailable"
done

SMOKE_SERVICE_NAME=$service SMOKE_VERIFY_ONLY=true \
  bash "$root/tests/grpc-smoke.sh" "$host"
