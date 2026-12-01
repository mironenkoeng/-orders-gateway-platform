# Orders Gateway — Local Kubernetes Platform

A reproducible, production-inspired platform for the stateless `orders-gateway` HTTP service. The entire stack runs locally through Docker Compose without cloud services or paid infrastructure.

## Quick start

Prerequisites: Linux x86-64 (target evaluation environment), Docker Engine with Docker Compose, internet access to pull images and Helm charts, and free local ports 6550, 8080, 3000, 9090 and 9093. Development was performed on Apple Silicon using Docker Desktop. Host `kubectl` is optional; the bootstrap container includes all required CLI tools.

From the repository root:

```sh
docker compose up -d --wait
```

Compose creates a dedicated k3d cluster, builds and imports the application image, installs Helm releases, and waits for the `ready` service to report healthy. No host-side cluster creation or manual Kubernetes deployment is required.

| Interface | Address |
|---|---|
| Production application | http://localhost:8080 |
| Application dashboard | http://localhost:3000/d/orders-gateway |
| Grafana | http://localhost:3000 |
| Prometheus | http://localhost:9090 |
| Alertmanager | http://localhost:9093 |
| Kubernetes API | https://127.0.0.1:6550 |

Grafana uses the assignment's local-only credentials: `admin` / `admin12345`.

```sh
export KUBECONFIG="$PWD/out/kubeconfig.yaml"
kubectl get nodes
kubectl get deployments -A
curl -fsS http://localhost:8080/version
```

Without host `kubectl`, use `docker compose exec bootstrap kubectl get nodes`.

To stop and resume while preserving the existing cluster and its data:

```sh
docker compose stop
docker compose start
```

## Architecture

```mermaid
flowchart TB
    compose[Docker Compose] --> boot[Bootstrap: Docker CLI, k3d, Helm, kubectl]
    compose --> ready[Ready service]
    boot --> cluster
    subgraph cluster[k3d / K3s: 1 server, 2 agents]
        ingress[Traefik: 2 replicas]
        subgraph dev[dev]
            d[Service app / Deployment app: 1 replica]
        end
        subgraph staging[staging]
            s[Service app / Deployment app: 1 replica]
        end
        subgraph prod[prod]
            p[Service app / Deployment app: 2–5 replicas]
            hpa[HPA and PDB]
            hpa --> p
        end
        ingress --> p
        subgraph monitoring[monitoring]
            prom[Prometheus]
            am[Alertmanager]
            hook[Local webhook receiver]
            alloy[Grafana Alloy]
            loki[Loki]
            grafana[Grafana]
            nodes[Node exporter / kube-state-metrics]
            nodes --> prom
            prom --> am --> hook
            alloy --> loki
            grafana --> prom
            grafana --> loki
        end
        prom --> d & s & p
        d & s & p --> alloy
    end
    client[Host HTTP client] --> lb[k3d load balancer :8080] --> ingress
    ready -. checks .-> cluster
```

### Key decisions

| Decision | Rationale and trade-off |
|---|---|
| k3d / K3s | Lightweight Kubernetes in Docker, with built-in metrics-server, local storage and network policy support. Three nodes allow workload spreading; they are not independent failure domains. |
| Helm | A reusable application chart and separate environment values avoid manifest duplication. Helm also provides release history and rollback. |
| Traefik | Two replicas provide ingress redundancy. Exact-path allowlisting exposes known public endpoints without exposing `/admin/*`. |
| CPU-based HPA | `/work` deliberately performs CPU-intensive work, making CPU utilization a useful scaling signal. Production scales between 2 and 5 replicas. |
| Local images | Docker builds and k3d image imports avoid a hosted registry. Previous images must be retained for rollback. |
| Observability | kube-prometheus-stack, Loki and Alloy provide metrics, searchable JSON logs, dashboards and alert routing using a compact local footprint. |
| Local persistent storage | Prometheus, Grafana, Loki and Alertmanager use PVCs with `local-path`. This survives normal stop/start, but not cluster deletion or underlying node/storage loss. |

## Repository layout

```text
app/                              Provided application and Dockerfile
bootstrap/                        Cluster creation, installation and health checks
helm/orders-gateway/              Reusable application chart and environment values
platform/traefik/                 Ingress configuration
monitoring/kube-prometheus-stack/  Metrics, dashboards, alert routing configuration
monitoring/loki/                  Log storage
monitoring/alloy/                 Kubernetes log collection
monitoring/dashboards/            Dashboard JSON, SLO rules and webhook receiver
scripts/                          Release and rollback commands
tests/                            k6 workload test
out/                              Generated kubeconfig and local evidence (not committed)
docker-compose.yml                Platform entry point
```

## Workloads and security

Every environment contains a Deployment and Service named `app`, with the label `app.kubernetes.io/name=app`. Only production is exposed through the public ingress.

| Setting | dev | staging | prod |
|---|---:|---:|---:|
| Replicas | 1 | 1 | 2–5 |
| CPU request / limit | 50m / 250m | 100m / 500m | 200m / 1000m |
| Memory request / limit | 64Mi / 128Mi | 64Mi / 128Mi | 64Mi / 128Mi |
| HPA | — | — | 70% CPU target |
| PDB | — | — | maxUnavailable: 1 |
| External ingress | No | No | Yes |

Rolling updates use `maxUnavailable: 0`, `maxSurge: 1`, readiness checks and a 5-second `minReadySeconds`. Startup and readiness probes use `/readyz`; liveness uses `/healthz`. A five-second preStop delay allows endpoint changes to propagate before SIGTERM. The application then has up to 25 seconds to drain connections within a 40-second termination grace period. Topology spread prefers different nodes; it is not a hard placement guarantee. PDBs protect against voluntary disruptions, not arbitrary failures.

The app runs as UID/GID 1000 with a read-only root filesystem, dropped capabilities, RuntimeDefault seccomp, no privilege escalation and no mounted service-account token. Network policies restrict inbound traffic to same-namespace pods, monitoring, and production ingress; application egress is denied because the service has no external dependencies. Administrative endpoints are reachable internally, not through the public ingress.

The application requires no confidential runtime credentials. The assignment's fixed Grafana password is a public development credential, not a production secret. Generated kubeconfig and local environment files must not be committed. Mounting the Docker socket gives the bootstrap container broad host Docker privileges; this is a local-only trust boundary, not a production deployment pattern.

## Release and rollback

From the repository root, build a new version and deploy it to dev:

```sh
docker compose exec bootstrap bash /workspace/scripts/release.sh dev v1.0.1
```

Promote the same image through staging and production:

```sh
docker compose exec bootstrap bash /workspace/scripts/release.sh staging v1.0.1
docker compose exec bootstrap bash /workspace/scripts/release.sh prod v1.0.1
curl -fsS http://localhost:8080/version
```

Use a new tag for each source change. Existing local images are reused for promotion; do not overwrite or prune tags required for rollback. The script imports the image into k3d, performs an atomic Helm upgrade and checks rollout status. Bootstrap preserves the current deployed image tag for each environment when the existing cluster is restarted.

To roll back, inspect the release history and verify the actual image tag of the desired revision:

```sh
docker compose exec bootstrap helm history orders-gateway -n prod
docker compose exec bootstrap helm get values orders-gateway -n prod --revision 2 --all
```

Then roll back to the appropriate revision (2 is an example from development, not a universal revision number):

```sh
docker compose exec bootstrap bash /workspace/scripts/rollback.sh prod 2
curl -fsS http://localhost:8080/version
```

Helm rollback restores the entire historical release, including configuration, not just the image tag. The `APP VERSION` column of Helm history reflects chart metadata; use `helm get values` and `/version` to confirm the deployed application version.

## Observability and SLOs

Prometheus scrapes application metrics from all environments using a ServiceMonitor, alongside Kubernetes and node metrics. The provisioned Orders Gateway dashboard provides request rate, HTTP 5xx rate, p95 latency, available versus desired replicas, CPU and memory. Select an environment using the dashboard variable. The bundled Kubernetes cluster dashboard provides cluster-wide resource visibility.

Grafana Alloy discovers application pods through the Kubernetes API and forwards stdout logs to Loki. In Grafana Explore, select Loki and run:

```logql
{namespace="prod"} | json
{namespace="prod"} | json | route="/work"
{namespace="prod"} | json | level="error"
```

Production SLOs (proposed targets, not measured 30-day attainment):

| SLO | Target | Error budget |
|---|---|---|
| Availability | 99.9% of measured requests do not return HTTP 5xx | 0.1% |
| Latency | 99% of measured requests complete within 250 ms | 1% |

SLIs cover `/work`, `/echo` and `/version`, excluding probes, administrative calls and metric scrapes. Availability is based on application HTTP responses, not end-to-end ingress availability. Latency uses the existing 250 ms histogram bucket. Prometheus rules implement the following 30-day-budget burn-rate thresholds:

| Alert | Windows (both must exceed threshold) | Burn rate |
|---|---|---:|
| Fast burn | 5 min and 1 hour | 14.4x |
| Slow burn | 30 min and 6 hours | 6x |

An additional alert detects zero available production replicas. Alerts route through Alertmanager to a local webhook receiver that writes JSON notifications to stdout:

```sh
kubectl logs -n monitoring deployment/alert-webhook
```

Prometheus retains 24 hours of metrics in this local deployment, so full 30-day SLO compliance cannot be calculated here. Missing traffic is not treated as a successful request. Live log tailing is not required; historical LogQL search was demonstrated.

## Troubleshooting and runbooks

### Platform does not start

```sh
docker compose ps -a
docker compose logs --tail=100 bootstrap
docker compose exec bootstrap helm list -A
kubectl get pods -A
kubectl get events -A --sort-by=.lastTimestamp
```

Check the failing Helm release or image pull, available Docker resources, port conflicts, and the bootstrap marker. If host kubectl connects to the wrong cluster, explicitly export `KUBECONFIG="$PWD/out/kubeconfig.yaml"` in that terminal. Do not delete the cluster as a first troubleshooting step.

### Availability alert

1. Check `/healthz`, `/readyz` and `/version` through the production ingress. The health endpoint alone does not prove successful business requests.
2. Check application pods, deployment availability, HPA, Service endpoints and Traefik.
3. Inspect application error-rate panels and Loki error logs.
4. Check Helm history and recent changes; roll back to a known-good revision if the release is responsible.
5. Verify HTTP 200 responses and observe alert recovery. Burn-rate windows can delay resolution.

```sh
curl -i 'http://localhost:8080/work?ms=10'
kubectl get pods,hpa,deploy -n prod
kubectl get endpointslices -n prod
kubectl logs -n prod -l app.kubernetes.io/name=app --tail=50
kubectl get pods -n ingress-system
```

### Latency alert

1. Inspect p95 latency by route, request rate, CPU and replica count.
2. Check HPA target utilization, scaling events, saturation and CPU throttling.
3. Identify recent releases or fault injection using application logs.
4. Reduce excessive load or revert the responsible change; tune capacity only within the resource budget.

```sh
kubectl top pods -n prod
kubectl describe hpa app -n prod
kubectl get events -n prod --sort-by=.lastTimestamp
```

### Controlled fault injection

For local testing only, set a fault on each production pod via its internal administrative endpoint:

```sh
for pod in $(kubectl get pods -n prod -l app.kubernetes.io/name=app -o name); do
  kubectl exec -n prod "$pod" -c app -- node -e '
    fetch("http://localhost:8080/admin/fault", {
      method: "POST", headers: {"Content-Type":"application/json"},
      body: JSON.stringify({error_rate: 1})
    }).then(r => r.text()).then(console.log)'
done
```

Generate requests and inspect Prometheus alerts, Alertmanager and webhook logs. Always restore normal behavior afterward by repeating the command with `JSON.stringify({error_rate: 0, latency_ms: 0})`. Faults are in-memory and pod-specific; newly created pods use their configured defaults.

## Load and recovery testing

```sh
docker run --rm -i --network orders-platform-net grafana/k6:0.54.0 run - < tests/load-test.js
```

The test ramps from 2 to 30 requests per second against `/work?ms=50`, with thresholds for failed requests, p95 latency and dropped iterations. Observe scaling with `kubectl get hpa -n prod -w`.

During continuous traffic, a single application pod or Traefik pod can be deleted to exercise controller-driven recovery. Deleting the Prometheus pod exercises StatefulSet recovery independently of the application data path.

### Development validation

| Check | Observed result |
|---|---|
| Application smoke test | Health, readiness, version, work and metrics endpoints responded correctly |
| Environment deployment | dev, staging and prod Helm releases installed |
| Ingress | HTTP 200 for health and version; HTTP 404 for external `/admin/fault` |
| Logs and dashboards | Production JSON log filtering and application metrics visualized in Grafana |
| Release and rollback | Production upgraded to v1.0.1 and rolled back to v1.0.0 |
| HPA scale-up | 2 to 5 replicas; peak CPU utilization 349% relative to requests |
| Component recovery | Application, ingress and monitoring recovery exercised locally; no quantified downtime report retained |
| Alert delivery | A real infrastructure alert was received by the webhook receiver |
| Compose readiness | Both bootstrap and ready services reported Healthy |
| Stop/start | Bootstrap healthy in 96.6 seconds; all three nodes returned Ready |
| Persistence | Four PVCs retained their original volumes; historical Loki logs remained searchable |
| Idle resources | About 0.47 CPU cores and 3.14 GiB memory across the three Kubernetes nodes, excluding some outer-container overhead |

The final k6 threshold report, exact release/rollback error count, historical Prometheus data verification, application-specific firing/resolved alert evidence, peak total resource usage, and a fresh Linux AMD64 installation timing are not recorded in the available validation results. These are not claimed as verified. The local restart result is not a clean-install timing measurement.

## Production cloud deployment and next steps

On EKS/GKE, use a managed Kubernetes control plane, independent nodes across availability zones, a private container registry with immutable digests, cloud load balancing and TLS, workload identity and a managed secrets service. Use cloud-backed persistent storage and object storage for logs, longer metric retention, replicated or managed observability, and external alerting integrations. Add end-to-end synthetic availability checks and ingress-level SLIs to capture errors invisible to application counters. Set workload and platform capacity from measured load, rather than relying on local defaults.

The local single-server k3d control plane, k3d load balancer, single-replica monitoring components and node-local volumes remain single points of failure. Namespace isolation is not equivalent to separate production clusters. Resource usage was sampled locally, not enforced as a platform-wide hard CPU/RAM quota. Docker socket access and cluster-admin bootstrap credentials are local development compromises.

### Scope and deferred work

The core platform was prioritized over optional GitOps and GitHub Actions CI/CD, distributed tracing, and the stretch Terraform sketch. These are not included. Additional production hardening would include automated clean-install CI on AMD64, image digest verification and signing, persistent notification evidence, stronger failure-domain placement, monitoring redundancy, explicit secret generation/management, and sustained peak-load validation.
