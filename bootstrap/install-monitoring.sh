#!/usr/bin/env bash

set -euo pipefail

cd /workspace

echo "Installing kube-prometheus-stack..."

helm repo add prometheus-community \
    https://prometheus-community.github.io/helm-charts \
    --force-update

helm repo update prometheus-community

helm upgrade --install monitoring \
    prometheus-community/kube-prometheus-stack \
    --version 80.0.0 \
    --namespace monitoring \
    --create-namespace \
    --values ./monitoring/kube-prometheus-stack/values.yaml \
    --set-string grafana.adminPassword="${GRAFANA_ADMIN_PASSWORD:-admin12345}" \
    --wait \
    --atomic \
    --timeout 5m

echo "Monitoring stack deployed."


echo "Installing application dashboards..."

helm upgrade --install dashboards \
    ./monitoring/dashboards \
    --namespace monitoring \
    --wait \
    --atomic \
    --timeout 2m

echo "Application dashboards deployed."