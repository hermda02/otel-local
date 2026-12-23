# LAN OpenTelemetry collector

Self-hosted logs, traces, and metrics in one Compose file: OpenTelemetry
Collector, Loki, Tempo, Prometheus, and Grafana.

**Trusted LAN only.** Ingestion and Grafana have no authentication or TLS.
Anyone who can reach Grafana can read telemetry. Do not expose these ports to
the internet or forward them through your router. Limit access with host and
network firewall rules; Docker's published ports may bypass uncomplicated
host firewall rules. Authentication/TLS are deferred, not implemented.

## Start

Requires Docker Engine, Docker Compose **2.23.1 or newer** (inline
`configs.content` support), and available host ports 3000, 4317, and 4318.
Allow at least 2 GiB of spare RAM for a small initial workload and size disk
space for your actual ingestion volume; these are not capacity guarantees.

```sh
docker compose config --quiet
docker compose up -d
docker compose ps
docker compose logs --tail=100
```

The deployment is self-contained in `compose.yaml`; no other configuration
file or hosted telemetry service is required. Images are version-pinned.
Initial image downloads need internet access. Services retry connections during
startup; successful container creation alone does not mean ingestion is ready.

Open **http://HOST_LAN_IP:3000** and use **Explore** to query the provisioned
Loki, Tempo, and Prometheus data sources. Anonymous access is read-only (Viewer);
there is no anonymous administrator access.
Fresh deployments do not create a default admin account. Manage provisioned
data sources in the Compose file; interactive administration/authentication is
outside this first version. Disabling initial account creation does not remove
accounts already present if you reuse an existing Grafana volume.

## Endpoints

Replace `HOST_LAN_IP` with the Docker host's LAN address. On the current host
this is **`192.168.1.83`**, so Grafana is at **http://192.168.1.83:3000**.
This address is not hard-coded into Compose and may change with DHCP.
Ports below are the defaults; see [Configuration and retention](#configuration-and-retention)
for overrides.

### LAN-facing interfaces

| Interface | Method | Address | Purpose |
| --- | --- | --- | --- |
| OTLP/gRPC | gRPC `Export` | `HOST_LAN_IP:4317` | Logs, traces, and metrics over plaintext gRPC |
| OTLP/HTTP logs | `POST` | `http://HOST_LAN_IP:4318/v1/logs` | Ingest log records |
| OTLP/HTTP traces | `POST` | `http://HOST_LAN_IP:4318/v1/traces` | Ingest spans |
| OTLP/HTTP metrics | `POST` | `http://HOST_LAN_IP:4318/v1/metrics` | Ingest metric data points |
| Grafana | `GET` | `http://HOST_LAN_IP:3000/` | Anonymous, read-only visualization |
| Grafana Explore | `GET` | `http://HOST_LAN_IP:3000/explore` | Query the three provisioned data sources |
| Grafana health | `GET` | `http://HOST_LAN_IP:3000/api/health` | Grafana/database health; does not test ingestion |

OTLP/HTTP accepts OTLP Protobuf with `Content-Type: application/x-protobuf`
or OTLP JSON with `Content-Type: application/json`. The request body must use
the OTLP schema: arbitrary JSON, plain text, and Prometheus text exposition
are not accepted telemetry payloads. Successful exports return HTTP `200`;
inspect `partialSuccess` for rejected items rather than treating every `200`
as complete delivery.

OTLP/gRPC exposes these standard service methods on the same port:

| Signal | Full gRPC method |
| --- | --- |
| Logs | `opentelemetry.proto.collector.logs.v1.LogsService/Export` |
| Traces | `opentelemetry.proto.collector.trace.v1.TraceService/Export` |
| Metrics | `opentelemetry.proto.collector.metrics.v1.MetricsService/Export` |

Use a compatible OTLP exporter or generated OTLP client. Port 4317 is not an
HTTP/JSON endpoint, and there is no `/v1/traces` URL path to configure for gRPC.
Neither transport requires credentials, API keys, client certificates, or TLS.

Only these interfaces are published. Loki, Tempo, and Prometheus APIs stay on
the Compose network, accessible to Grafana and the collector. The collector
has no published `/health` or `/metrics` endpoint. Opening port 4318 in a browser
issues a `GET`, not a telemetry export; a `404`/`405` there is not an ingestion test.

### Internal backend interfaces

These Docker DNS addresses are for communication **inside the Compose network**,
not for devices on the LAN. Backends have no published host ports.

| Backend | Internal base URL | Readiness (`GET`) | Collector ingestion (`POST`) | Query (`GET`) |
| --- | --- | --- | --- | --- |
| Loki | `http://loki:3100` | `/ready` | `/otlp/v1/logs` | `/loki/api/v1/query_range` |
| Tempo | `http://tempo:3200` | `/ready` | `http://tempo:4318/v1/traces` | `/api/traces/TRACE_ID`, `/api/search` |
| Prometheus | `http://prometheus:9090` | `/-/ready` | `/api/v1/otlp/v1/metrics` | `/api/v1/query` |

Tempo's query/readiness API and ingestion receiver use different ports.
All three collector exporters use OTLP/HTTP internally, regardless of which
OTLP transport the device uses. Ingestion follows:

- Logs: device → collector → Loki.
- Traces: device → collector → Tempo.
- Metrics: device → collector → Prometheus's OTLP receiver; no device scraping.
- Queries: browser → Grafana → the selected backend.

Grafana also proxies queries at
`http://HOST_LAN_IP:3000/api/datasources/proxy/uid/DATASOURCE_UID/BACKEND_PATH`.
The provisioned data source UIDs are `loki`, `tempo`, and `prometheus`.
This proxy makes permitted backend requests reachable through Grafana; keeping
backend ports unpublished does **not** make the stored telemetry private from
LAN users.

## Configure devices

For SDKs supporting the standard OpenTelemetry environment variables:

```sh
export OTEL_SERVICE_NAME=my-device
export OTEL_RESOURCE_ATTRIBUTES=service.instance.id=device-01
export OTEL_EXPORTER_OTLP_PROTOCOL=http/protobuf
export OTEL_EXPORTER_OTLP_ENDPOINT=http://HOST_LAN_IP:4318
export OTEL_EXPORTER_OTLP_METRICS_TEMPORALITY_PREFERENCE=cumulative
```

Alternatively use `OTEL_EXPORTER_OTLP_PROTOCOL=grpc` with
`OTEL_EXPORTER_OTLP_ENDPOINT=http://HOST_LAN_IP:4317`. Depending on the SDK,
plaintext gRPC may also require `OTEL_EXPORTER_OTLP_INSECURE=true`.
Instrumentation and exporters must be enabled in the application; environment
variables alone do not instrument an application.

For signal-specific HTTP endpoint settings, use the complete paths:
`/v1/logs`, `/v1/traces`, and `/v1/metrics`. The shared endpoint above is a
base URL; SDKs append the paths.

Use cumulative temporality for counters and histograms when exporting to this
Prometheus configuration. Metric/label names are normalized to Prometheus
conventions: dots become underscores and type/unit suffixes may be appended.
`service.name` is available as `service_name` and also contributes to `job`;
`service.instance.id` contributes to `instance`.

### Send a log without an SDK

With Bash, `curl`, and `jq`, send a current-time OTLP JSON log:

```sh
HOST_LAN_IP=192.168.1.83
now="$(date +%s)000000000"
jq -nc --arg now "$now" '{
  resourceLogs: [{
    resource: {
      attributes: [{key: "service.name", value: {stringValue: "my-device"}}]
    },
    scopeLogs: [{
      scope: {name: "manual-check"},
      logRecords: [{
        timeUnixNano: $now,
        severityText: "INFO",
        body: {stringValue: "hello from my-device"}
      }]
    }]
  }]
}' | curl --fail-with-body --show-error \
  -H 'Content-Type: application/json' --data-binary @- \
  "http://${HOST_LAN_IP}:4318/v1/logs"
```

This writes a real log subject to the configured retention policy. An empty
JSON response or `partialSuccess` with zero rejected records means the collector
accepted the export, not that it was durably stored. Use the query below to
verify arrival. For complete traces/metrics submissions and assertions, use
the [verification scripts](#verification).

## Query telemetry

In Grafana **Explore**, select a data source and a time range covering the
submission. No sign-in is needed, and no dashboards are pre-created.

| Data source | Example | Expected result |
| --- | --- | --- |
| Loki | LogQL: `{service_name="my-device"}` | Logs from the example device, including the manual test message |
| Tempo | TraceQL: `{ resource.service.name = "my-device" }` | Matching application traces, if that device has emitted spans |
| Tempo | Query type **Trace ID**, then paste the ID | The corresponding trace; the HTTP smoke test prints its trace ID |
| Prometheus | PromQL: `otel_smoke_value` | Gauge value `42` after running `tests/smoke.sh` |

Loki normalizes the OTLP resource attribute `service.name` to the index label
`service_name`; Tempo retains `resource.service.name`. Prometheus also
normalizes names: the smoke test's `otel.smoke.value` becomes `otel_smoke_value`.
Do not expect metrics or traces from the manual log submission alone.
Batching and indexing introduce a delay, and Tempo search excludes the newest
30 seconds by default; a known trace ID can be queried directly.

For example, query logs through Grafana's anonymous proxy without publishing Loki:

```sh
HOST_LAN_IP=192.168.1.83
curl --fail --silent --show-error --get \
  "http://${HOST_LAN_IP}:3000/api/datasources/proxy/uid/loki/loki/api/v1/query_range" \
  --data-urlencode 'query={service_name="my-device"}'
```

The same pattern supports
`/api/datasources/proxy/uid/tempo/api/traces/TRACE_ID` for a known trace ID and
`/api/datasources/proxy/uid/prometheus/api/v1/query?query=otel_smoke_value`
for the sample metric. Use URL encoding for more complex query expressions.

## Configuration and retention

Defaults work without an `.env` file. To override them:

```sh
cp .env.example .env
# Edit .env, then apply changes:
docker compose config --quiet
docker compose up -d --force-recreate
```

Use recreation rather than `docker compose restart`: restart does not apply
changed environment values, command arguments, or inline configurations.
Recreation briefly interrupts ingestion and can lose collector-buffered data.

| Variable | Default | Meaning |
| --- | --- | --- |
| `LISTEN_ADDRESS` | `0.0.0.0` | Host interface for published ports; set to the host's trusted LAN IPv4 address to narrow exposure |
| `OTLP_GRPC_PORT` | `4317` | Host gRPC port |
| `OTLP_HTTP_PORT` | `4318` | Host HTTP port |
| `GRAFANA_PORT` | `3000` | Host Grafana port |
| `LOG_RETENTION` | `720h` | Loki retention; minimum `24h` |
| `TRACE_RETENTION` | `720h` | Tempo block retention |
| `METRIC_RETENTION` | `720h` | Prometheus TSDB retention |
| `OTEL_QUEUE_BYTES` | `16777216` | Queue capacity in serialized bytes **per exporter** |
| `OTEL_RETRY_MAX_ELAPSED_TIME` | `60s` | Maximum retry elapsed time per batch |

Use positive durations in hours for portability, e.g. `168h` (7 days),
`720h` (30 days), or `2160h` (90 days). Do not use `30d` for Tempo or collector
retry settings. Zero retention/retry values can have special unlimited/default
semantics and are not recommended.

Retentions are independent. Changing log retention does not change trace or
metric retention. Loki compaction runs every 10 minutes with a 2-hour deletion
delay; Tempo schedules retention work hourly; Prometheus deletes expired
blocks during its normal TSDB cleanup. Cleanup is asynchronous and block/chunk
based, so the configured duration is not an exact deletion deadline. Recent
in-memory or WAL data may remain visible until it is flushed and cleaned up.

Thirty days is a retention policy, **not reserved disk capacity**. Ensure enough
free space for telemetry, indexes, WALs, and cleanup overhead. Increasing
retention cannot recover already-deleted data.

## Storage and failure behavior

Named Docker volumes retain Loki data/WAL, Tempo blocks/WAL/work state,
Prometheus TSDB/WAL, and Grafana state.
Keep the Compose project name stable: changing `-p` or the project directory
can select new volumes rather than reuse the existing data.

```sh
# Stop and remove containers/network; keep stored data:
docker compose down
docker compose up -d
```

**Do not use `docker compose down --volumes` unless you intend to delete all
stored telemetry and Grafana state.** Volumes are not backups.

The collector has no persistent volume or disk-backed queue. Each exporter has
a bounded 16 MiB in-memory queue, two sending workers, a 5-second request timeout,
and retries starting at 1 second, capped at 10-second intervals, with a 60-second
retry budget per batch. Exporter-level batching flushes every second or 1,024 items.
The memory limiter applies backpressure before the collector's 512 MiB
container memory limit is reached.

Temporary failures are retried. Queue overflow, exhausted retries, permanently
invalid requests, process failure, or container recreation can lose telemetry.
Ingestion acknowledgement is **not** a durable-storage guarantee. Export failures
and dropped data are reported through collector logs:

```sh
docker compose logs --tail=200 collector
```

After a backend recovers, delivery resumes without configuration changes.
No source scraping, syslog, dashboards, SSO, or TLS is configured.

## Health and troubleshooting

Run Compose commands from this directory, using the same project name and
environment settings used to start the deployment.

```sh
docker compose ps
docker compose logs --tail=100 collector loki tempo prometheus grafana
curl --fail --silent --show-error http://192.168.1.83:3000/api/health
```

Grafana health should report `"database": "ok"`. Containers can be running while
Grafana is still initializing its database or backends are joining their rings;
allow startup to finish. Grafana health alone does not prove the backend data
sources or collector pipelines work. The smoke tests verify actual delivery
and queries.

Check each backend's readiness through Grafana without publishing extra ports:

```sh
GRAFANA_URL=http://192.168.1.83:3000
curl --fail --show-error "$GRAFANA_URL/api/datasources/proxy/uid/loki/ready"
curl --fail --show-error "$GRAFANA_URL/api/datasources/proxy/uid/tempo/ready"
curl --fail --show-error "$GRAFANA_URL/api/datasources/proxy/uid/prometheus/-/ready"
```

Readiness can return `503` during startup or ring stabilization; inspect the
response body for the reason and any waiting period, then check again.
A readiness response confirms neither end-to-end ingestion nor historical data
availability.

| Symptom | Check |
| --- | --- |
| Connection refused | Container status/logs, correct host address, published port, and startup completion |
| Works on the host, not another LAN device | `LISTEN_ADDRESS`, host/network firewalls, routing, and Wi-Fi client isolation; `localhost` on a device means that device, not the Docker host |
| OTLP `404`/`405` | Use HTTP `POST` with the correct `/v1/…` path on 4318, or a gRPC exporter on 4317 |
| Rejected telemetry or HTTP `400` | OTLP body/content type, valid current timestamps, and exporter/backend logs |
| HTTP `429`/`503` or gRPC `ResourceExhausted`/`Unavailable` | Backpressure, memory/queue capacity, backend availability, and sender retry behavior |
| Accepted telemetry missing from Explore | Correct data source/time range/service identifier, batching/indexing delay, and collector export failures |
| Metrics missing or renamed | Cumulative temporality, Prometheus name/label normalization, and collector/Prometheus logs |
| Data disappeared after recreation | Same Compose project and named volumes, no volume deletion, retention policy, and available disk space |

For an ordinary stop/start without removing containers, use
`docker compose stop` followed by `docker compose start`. To apply changed
settings, follow the recreation procedure above instead.

## Verification

With Bash, `curl`, and `jq` installed:

```sh
# Static checks; starts no containers and does not modify .env:
bash tests/config.sh

# Running deployment: submit all three signals over OTLP/HTTP, then check
# that each is queryable through anonymous Grafana:
bash tests/smoke.sh HOST_LAN_IP

# Linux with Docker: also verify all signals over plaintext OTLP/gRPC.
# Downloads the version-pinned telemetrygen test image on first use:
bash tests/grpc-smoke.sh HOST_LAN_IP
```

For non-default published ports, pass `OTLP_HTTP_PORT`, `OTLP_GRPC_PORT`, and
`GRAFANA_PORT` as appropriate to the smoke test environment. The scripts do not
read `.env` automatically.
Run the smoke test from another LAN device to verify actual network reachability;
a successful localhost check does not validate LAN firewall/routing rules.

To check persistence, run `tests/smoke.sh` with `SMOKE_STATE_FILE` pointing to a
new JSON file. Remove/recreate containers **without deleting volumes**, then
rerun with the same file and `SMOKE_VERIFY_ONLY=true`. This queries the original
signals without resubmitting them; run within an hour of the initial submission.

`tests/outage.sh` is a **disruptive, Linux-only** check: it stops/restarts each
backend in an explicitly selected disposable Compose project, submits marked
signals during the outages, checks collector retry logs, and verifies eventual
delivery through Grafana. It does not delete volumes. Never run it against a
deployment serving real devices:

```sh
ALLOW_DISRUPTIVE_TESTS=true COMPOSE_PROJECT_NAME=YOUR_DISPOSABLE_PROJECT \
  OTLP_GRPC_PORT=14317 GRAFANA_PORT=13000 bash tests/outage.sh 127.0.0.1
```

This short-outage test uses the normal retry budget; it does not prove behavior
after queue overflow, retry exhaustion, or retention expiry.
