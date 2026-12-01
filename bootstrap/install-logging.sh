#!/usr/bin/env bash

set -euo pipefail

cd /workspace

helm repo add grafana \
    https://grafana.github.io/helm-charts \
    --force-update

helm repo update grafana

echo "Installing Loki..."

helm upgrade --install loki grafana/loki \
    --version 6.46.0 \
    --namespace monitoring \
    --create-namespace \
    --values ./monitoring/loki/values.yaml \
    --wait \
    --atomic \
    --timeout 5m

echo "Installing Alloy..."

helm upgrade --install alloy grafana/alloy \
    --version 1.4.0 \
    --namespace monitoring \
    --values ./monitoring/alloy/values.yaml \
    --wait \
    --atomic \
    --timeout 5m

echo "Logging stack deployed."