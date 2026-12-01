# Platform / SRE Lab — Broken Deployment

You were given a **`kubeconfig.yaml`** and a **`lab.yaml`**. You only need
`kubectl` — no cloud SDK, no login, nothing to build.

## Scenario

You are joining an on-call handoff. A platform service, **`core-api`** (a FastAPI
app backed by Postgres), plus its supporting stack — two Postgres databases, two
one-shot DB-migration jobs, a local Temporal server, and a Temporal **worker** —
are deployed to a Kubernetes namespace that is **failing and has unsafe defaults**.

## Connect

```bash
export KUBECONFIG=./kubeconfig.yaml
kubectl get pods                 # you're scoped to your own namespace
kubectl apply -f lab.yaml        # deploy the (broken) stack
kubectl get pods -w              # ~1–2 min for the cluster to schedule pods
```

## What's running

| Workload | What it is |
|---|---|
| `core-api` | FastAPI service. Liveness `GET /health`; readiness `GET /health/ready` (checks DB + that `OPENAI_API_KEY` and a JWT secret are set). Listens on **8080**. |
| `data-pipeline-temporal` | Long-running Temporal **worker**. Serves `GET /health` on 8080. |
| `core-db`, `custom-db` | Postgres 17. |
| `migrate-core-db`, `migrate-custom-db` | One-shot Alembic migration `Job`s. |
| `temporal` | Local Temporal dev server. |

## Your task (45–60 min)

1. **Diagnose** what's broken or risky — across runtime, security, and operability.
2. **Fix the highest-impact issues** by editing `lab.yaml` and re-applying. Aim for
   `core-api` **Running + Ready** and reachable via its Service.
3. Discuss with your interviewer (or leave a short **`NOTES.md`**):
   what you changed and why, what you'd do next, risks you deliberately deferred,
   and questions you'd ask the team.

Don't boil the ocean. Prioritize production safety, debuggability, and clear
communication over fixing everything.

### Definition of "working"

```bash
kubectl get pods                          # core-api READY 1/1, no CrashLoop
kubectl port-forward svc/core-api 8080:8080
curl -s localhost:8080/health/ready       # HTTP 200, all checks "ok"
```

## Notes

- Placeholder secrets and a stubbed `OPENAI_API_KEY` are expected — no real keys
  exist here and nothing calls a real external API.
- The cluster enforces `NetworkPolicy`. Reason about network posture from the
  manifests if possible.
- Your access is scoped to your namespace; cluster-wide actions will be denied.
