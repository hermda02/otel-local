# Phase 2: Telemetry and Validation

Deliver all three OTLP pipelines, anonymous Grafana queries, bounded failure handling, and verified storage lifecycle behavior.

## Exit Criteria

- [ ] A LAN device can send logs, traces, and metrics over both plaintext OTLP transports without credentials.
- [x] Grafana can query each ingested signal without requiring a login.
- [ ] Backend outages exercise bounded in-memory buffering, observable delivery failures, and automatic recovery.
- [ ] Stored telemetry survives container recreation, and retention cleanup is verified using disposable test storage.

## P02-001 Connect OTLP logs to Loki

Configure the collector's logs pipeline and Loki ingestion in the Compose deployment so device logs received over either OTLP transport become queryable in Loki.

Covers: FR-1, FR-5, FR-7
Depends on: P01-001, P01-002, P01-003

- [ ] From a LAN device, send an OTLP/gRPC log with a unique message and service identifier to port 4317 without credentials; an internal Loki query returns that message.
- [ ] Repeat over OTLP/HTTP on port 4318 with a distinct message; an internal Loki query returns the second message.
- [x] Verification includes repeatable submission and query commands with explicit expected identifiers, without publishing the Loki API.

## P02-002 Connect OTLP traces to Tempo

Configure the collector's traces pipeline and Tempo ingestion in the Compose deployment so traces received over either OTLP transport become queryable by trace ID.

Covers: FR-2, FR-5, FR-7
Depends on: P01-001, P01-002, P01-003

- [ ] From a LAN device, send a known OTLP/gRPC trace to port 4317 without credentials; an internal Tempo query returns its trace ID and expected span.
- [ ] Repeat over OTLP/HTTP on port 4318 using a distinct trace ID; Tempo returns the second trace.
- [x] Verification includes repeatable submission and query commands with explicit trace IDs, without publishing the Tempo API.

## P02-003 Connect OTLP metrics to Prometheus

Configure the collector's metrics pipeline and compatible Prometheus ingestion in the Compose deployment so device metrics become queryable without requiring source-device scraping.

Covers: FR-3, FR-5, FR-7
Depends on: P01-001, P01-002, P01-003

- [ ] From a LAN device, send a known OTLP/gRPC metric to port 4317 without credentials; an internal Prometheus query returns its expected value and identifying labels.
- [ ] Repeat over OTLP/HTTP on port 4318 with a distinguishable metric series; Prometheus returns the second series.
- [x] Verification includes repeatable submission and query commands and accounts explicitly for any metric-name or label translation.
- [x] Prometheus remains unpublished, and no source-device scraping is required.

## P02-004 Provision anonymous Grafana queries

Configure Grafana connections to Loki, Tempo, and Prometheus using their internal service addresses. Provide anonymous query access without adding dashboards or authentication infrastructure.

Covers: FR-6, FR-7
Depends on: P02-001, P02-002, P02-003

- [x] On a fresh deployment, all three data sources are available without manually entering their connection details.
- [ ] From a LAN browser without a login session or credentials, Grafana opens over HTTP and can query each data source.
- [x] Queries return the known log message, trace ID, and metric series submitted in the pipeline checks.
- [x] Backend API ports remain unpublished while Grafana performs these queries.

## P02-005 Bound collector buffering and verify outage recovery

Configure finite in-memory exporter queues and retry limits for all three pipelines. Verify failure behavior through collector logs or internal metrics without adding disk-backed queues.

Covers: FR-10
Depends on: P02-001, P02-002, P02-003

- [x] Effective collector configuration specifies finite queue and retry limits for every delivery pipeline and does not configure persistent queue storage.
- [x] For each backend independently, a brief outage followed by recovery within retry limits delivers a marked batch accepted into the queue.
- [ ] With temporarily reduced test limits, a sustained outage exhausts the queue or retry budget and produces an observable delivery failure or drop in collector logs or internal metrics.
- [x] After each backend recovers, a newly submitted marked signal becomes queryable without editing collector configuration.
- [ ] Restarting the collector with pending telemetry does not rely on replaying an on-disk queue; subsequent telemetry is delivered after restart.
- [x] Verification instructions identify the actual queue and retry bounds and explicitly state that pending in-memory telemetry can be lost.

## P02-006 Verify telemetry persistence and retention cleanup

Complete storage lifecycle validation using known ingested signals and disposable Compose project volumes. Keep destructive checks isolated from any operator's existing deployment.

Covers: FR-8, FR-9
Depends on: P01-002, P01-003, P02-001, P02-002, P02-003, P02-004

- [x] Ingest a known log, trace, and metric and confirm all three are queryable before removing containers.
- [ ] Remove and recreate the deployment without deleting its volumes; all three unexpired signals and a saved Grafana configuration change remain available.
- [ ] In an isolated test deployment, apply supported shortened retention policies and verify expired test data is removed after each backend's normal cleanup cycle.
- [ ] Retention checks state the selected backend versions' supported minimum durations and cleanup intervals, rather than assuming immediate expiry or requiring a 30-day wait.
- [ ] Increase retention after confirming deletion; the deleted test data does not reappear.
- [ ] Explicitly delete only the disposable test project's volumes and recreate it; previously stored test signals and the saved configuration change are absent.
