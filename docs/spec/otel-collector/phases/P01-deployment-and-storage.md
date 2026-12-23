# Phase 1: Deployment and Storage

Deliver the single-file Compose deployment with isolated backends, persistent volumes, and configurable retention.

## Exit Criteria

- [x] One Compose file starts the collector, Grafana, Loki, Tempo, and Prometheus without separately deployed storage.
- [x] Only OTLP ingestion and Grafana have published host ports.
- [x] Backend and Grafana state use persistent Docker volumes.
- [x] Each telemetry backend defaults to 30-day retention and accepts an independent override without rebuilding images.

## P01-001 Define the single-file Compose deployment

Define the collector, Grafana, Loki, Tempo, and Prometheus in the single Compose file, including the configuration needed to start each service. Publish plaintext OTLP/gRPC on 4317, OTLP/HTTP on 4318, and Grafana on a documented host port. Keep backend API ports unpublished.

Covers: FR-4, FR-5, FR-7

- [x] `docker compose config --quiet` succeeds using the deployment file and documented prerequisites.
- [x] `docker compose up -d` starts all five services without separately deployed telemetry services, and each service reaches its ready state.
- [x] Inspection of the resolved Compose configuration and running port mappings shows only collector OTLP ports and Grafana published to the host.
- [ ] From another LAN device, ports 4317 and 4318 are reachable and Grafana opens over HTTP without a login.
- [x] Deployment instructions identify prerequisites, the start command, the host address and published ports, and the trusted-LAN-only security boundary.

## P01-002 Attach persistent backend and Grafana volumes

Attach persistent Docker volumes to each backend's required durable storage locations and Grafana's state directory. Ensure container users can write their state without relying on container writable layers.

Covers: FR-8
Depends on: P01-001

- [x] Runtime mount inspection confirms Loki, Tempo, Prometheus, and Grafana store their durable state in Docker volumes.
- [x] All four services start without storage permission errors and create their expected state files on those volumes.
- [ ] A saved Grafana configuration change remains after removing and recreating its container without deleting its volume.
- [x] Deployment instructions distinguish container recreation from explicit volume deletion and warn that deleting volumes loses stored state.

## P01-003 Configure independent retention policies

Configure active retention enforcement for Loki, Tempo, and Prometheus, with separate operator-controlled durations defaulting to 30 days. Include the documented procedure required to apply changes without rebuilding images.

Covers: FR-9
Depends on: P01-001, P01-002

- [x] With no overrides, inspection of each backend's effective settings shows a 30-day retention policy and its required cleanup mechanism enabled.
- [x] Changing only log retention to a different supported duration changes Loki's effective policy while Tempo and Prometheus remain at 30 days.
- [x] Equivalent isolated overrides work for trace retention and metric retention.
- [x] Overrides take effect through the documented restart or recreation procedure, using the same images and preserving existing volumes.
- [x] Instructions describe supported duration formats, backend retention granularity, disk-capacity considerations, and the fact that increasing retention cannot restore deleted data.
