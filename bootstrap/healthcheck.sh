#!/usr/bin/env bash

set -euo pipefail

export KUBECONFIG=/tmp/kubeconfig.yaml

umask 077
cp /workspace/out/kubeconfig.yaml "$KUBECONFIG"

kubectl config set-cluster k3d-orders \
    --server=https://k3d-orders-server-0:6443 \
    >/dev/null

# Kubernetes API
kubectl --request-timeout=5s get --raw='/readyz' >/dev/null

# Application environments
for ENV in dev staging prod; do
    kubectl -n "$ENV" wait \
        --for=condition=Available deployment/app \
        --timeout=2s
done

# Ingress Controller
kubectl -n ingress-system wait \
    --for=condition=Available deployment/traefik \
    --timeout=2s

# Monitoring components
kubectl -n monitoring wait \
    --for=condition=Available \
    deployment/monitoring-grafana \
    deployment/alloy \
    deployment/loki-gateway \
    deployment/alert-webhook \
    --timeout=2s

kubectl -n monitoring wait \
    --for=jsonpath='{.status.readyReplicas}'=1 \
    statefulset/loki \
    --timeout=2s

# External application path
curl -fsS --max-time 5 \
    http://k3d-orders-serverlb/readyz >/dev/null

# Monitoring endpoints
curl -fsS --max-time 5 \
    http://k3d-orders-serverlb:30030/api/health >/dev/null

curl -fsS --max-time 5 \
    http://k3d-orders-serverlb:30090/-/ready >/dev/null

curl -fsS --max-time 5 \
    http://k3d-orders-serverlb:30093/-/ready >/dev/null

echo "Platform is healthy."