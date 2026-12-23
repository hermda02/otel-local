# OpenTelemetry Collector Setup

A self-hosted OpenTelemetry Collector setup for collecting and forwarding logs, traces, and metrics, deployed through one Docker Compose file and accessible to devices on the local network.

## Status

- Stage: Ready
- Slug: otel-collector

## Problem

The project needs a single self-hosted deployment that handles OTLP logs, traces, and metrics from devices on a trusted local network, with a shared interface for querying the collected data.

## Scope

**In**

- Collection and forwarding of logs, traces, and metrics through an OpenTelemetry Collector.
- Self-hosted storage backends for all three signals.
- Deployment through a single Docker Compose file.
- Access from devices on the local network.
- OTLP ingestion from devices.
- Grafana for visualization, Loki for logs, Tempo for traces, and Prometheus for metrics.
- Persistent storage with configurable retention, defaulting to 30 days for each signal.
- Bounded in-memory buffering for transient delivery failures.

**Out**

- Authentication, SSO, and TLS in the first version; authentication and TLS are deferred to later versions, with the authentication mechanism undecided.
- Non-OTLP collection, including syslog, file/container log collection, and Prometheus scraping of source devices.
- Disk-backed collector queues and guarantees of lossless telemetry delivery.

## Constraints

- All required services must run as a self-hosted Docker Compose deployment defined in one Compose file.
- The first version is intended for a trusted LAN and must not require authentication or TLS for its user-facing ingestion and visualization interfaces.

## Requirements

### FR-1 Logs

The setup must receive OTLP logs from devices and forward them to Loki.

- When a device sends a known OTLP test log and Loki is available, then that log is queryable in Loki.

### FR-2 Traces

The setup must receive OTLP traces from devices and forward them to Tempo.

- When a device sends a known OTLP test trace and Tempo is available, then that trace is queryable in Tempo.

### FR-3 Metrics

The setup must receive OTLP metrics from devices and make them available in Prometheus.

- When a device sends a known OTLP test metric and Prometheus is available, then that metric is queryable in Prometheus.

### FR-4 Single-file deployment

The setup must define the collector and all required self-hosted backend services in one Docker Compose file.

- When the operator starts the deployment using that file and its documented prerequisites, then the collector and the selected backends start without requiring separately deployed telemetry storage services.

### FR-5 Local-network access

The setup must expose OTLP/gRPC on port 4317, OTLP/HTTP on port 4318, and Grafana to devices on the local network, while keeping Loki, Tempo, and Prometheus APIs internal to the Compose network.

- When a local-network device submits supported test telemetry through either OTLP transport at the configured host address, then the collector receives it and forwards it to the corresponding backend.
- When an operator accesses Grafana from a local-network device, then its query interface is reachable.
- When the deployment starts, then Loki, Tempo, and Prometheus have no published host ports.

### FR-6 Shared visualization

The setup must provide Grafana with usable connections to Loki, Tempo, and Prometheus.

- When known test logs, traces, and metrics have been ingested, then an operator can query each signal through Grafana.

### FR-7 No first-version authentication

The first version must accept supported telemetry without credentials and provide Grafana access without a login or TLS.

- When a trusted-LAN device sends valid OTLP telemetry without credentials over a supported plaintext transport, then authentication does not block ingestion.
- When an operator opens Grafana over HTTP, then the operator can query telemetry without signing in.

### FR-8 Persistent storage

The setup must use persistent Docker volumes for Loki, Tempo, Prometheus, and Grafana state.

- When containers are removed and recreated without deleting their volumes, then previously stored telemetry that has not expired remains queryable and saved Grafana configuration remains available.
- When the operator explicitly deletes the volumes, then recovery of the deleted state is not guaranteed.

### FR-9 Configurable retention

The setup must default to 30-day retention for logs, traces, and metrics and allow the operator to configure retention for each signal without rebuilding images.

- When started with default settings, then Loki, Tempo, and Prometheus each have a 30-day retention policy.
- When the operator changes a signal's retention setting to a supported duration and applies the documented restart or recreation procedure, then its backend uses the new policy.
- When data ages beyond the configured retention period, then it becomes eligible for removal through the backend's normal retention process; exact deletion at the expiry instant is not required.
- When retention is increased after older data has already been deleted, then the setup does not promise to restore that data.

### FR-10 Bounded buffering and failure behavior

The collector must use bounded in-memory buffering and retries for transient backend failures, without a disk-backed delivery queue.

- When a backend becomes temporarily unavailable, then the collector buffers and retries delivery within its configured queue and retry limits.
- When those limits are exceeded, then telemetry may be dropped and the failure or drop is observable through collector logs or internal metrics.
- When the collector restarts, then delivery of telemetry held only in memory is not guaranteed.
- When a failed backend recovers, then newly received valid telemetry can again reach that backend without manual collector reconfiguration.

## Open Questions

- None
