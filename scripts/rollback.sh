#!/usr/bin/env bash

set -euo pipefail

ENV="${1:?Usage: rollback.sh <environment> <revision>}"
REVISION="${2:?Helm revision is required}"

case "$ENV" in
    dev|staging|prod) ;;
    *) echo "Invalid environment: $ENV"; exit 1 ;;
esac

echo "Rolling back ${ENV} to revision ${REVISION}..."

helm rollback orders-gateway "${REVISION}" \
    --namespace "${ENV}" \
    --wait \
    --cleanup-on-fail \
    --timeout 3m

kubectl rollout status deployment/app \
    -n "${ENV}" --timeout=180s

echo "Rollback completed successfully."