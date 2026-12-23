# Decision Log — otel-collector

## D-1 — Cover all three telemetry signals

- **Decision:** Define a simple OpenTelemetry Collector setup covering logs, traces, and metrics.
- **Why:** The requested setup must handle all three signals.

## D-2 — Single Docker Compose deployment

- **Decision:** Define all required services in one Docker Compose file.
- **Why:** The operator requested a single-file Compose deployment.

## D-3 — Self-hosted backends

- **Decision:** Include self-hosted telemetry storage rather than depending on hosted telemetry services.
- **Why:** The operator selected a self-hosted option.
- **Rejected:** Hosted telemetry backends, because the requested setup is self-hosted.

## D-4 — Local-network availability

- **Decision:** Make telemetry ingestion accessible to devices on the local network.
- **Why:** The setup must serve local-network devices, not only applications on the Docker host.

## D-5 — Grafana observability stack

- **Decision:** Use Grafana for visualization, Loki for logs, Tempo for traces, and Prometheus for metrics.
- **Why:** The operator accepted the proposed self-hosted stack covering all three signals.

## D-6 — OTLP device telemetry

- **Decision:** Limit initial source collection to devices sending OTLP telemetry.
- **Why:** The operator confirmed that devices send OTLP.
- **Rejected:** Additional source collection methods in the first version, because they are not needed for the confirmed sources.

## D-7 — Trusted-LAN first version

- **Decision:** Require no authentication or TLS for ingestion or Grafana in the first version. Defer authentication and TLS to later versions; SSO is a possibility, not a selected mechanism.
- **Why:** The operator identified the network as trusted and requested no authentication in the first pass.

## D-8 — LAN interfaces and backend isolation

- **Decision:** Support OTLP/gRPC on port 4317 and OTLP/HTTP on port 4318. Expose ingestion and Grafana to the LAN, but do not publish backend API ports.
- **Why:** The operator accepted both OTLP transports and limiting LAN exposure to ingestion and Grafana.

## D-9 — Persistent volumes and configurable 30-day retention

- **Decision:** Persist backend and Grafana state in Docker volumes. Default each signal to 30-day retention, configurable per signal without rebuilding images.
- **Why:** The operator requested persistent volumes, a 30-day retention period, and configurable retention.
- **Rejected:** The proposed seven-day default, in favor of the requested 30 days.

## D-10 — Bounded in-memory delivery buffering

- **Decision:** Use bounded in-memory collector buffering and retries, accepting possible telemetry loss when limits are exceeded or the collector restarts.
- **Why:** The operator accepted this simpler first-version failure behavior.
- **Rejected:** Disk-backed collector buffering in the first version, because the operator accepted the simpler in-memory option.
