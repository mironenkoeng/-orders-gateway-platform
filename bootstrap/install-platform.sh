#!/usr/bin/env bash

set -euo pipefail

cd /workspace

echo "Installing Traefik..."

helm repo add traefik https://traefik.github.io/charts --force-update
helm repo update traefik

helm upgrade --install traefik traefik/traefik \
    --version 43.0.0 \
    --namespace ingress-system \
    --create-namespace \
    --values ./platform/traefik/values.yaml \
    --wait \
    --atomic \
    --timeout 5m