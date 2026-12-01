#!/usr/bin/env bash

set -euo pipefail

cd /workspace

ENV="${1:?Usage: release.sh <environment> <version>}"
VERSION="${2:?Version is required}"

case "$ENV" in
    dev|staging|prod) ;;
    *) echo "Invalid environment: $ENV"; exit 1 ;;
esac

IMAGE="orders-gateway:${VERSION}"

if docker image inspect "$IMAGE" >/dev/null 2>&1; then
    echo "Reusing existing immutable image: ${IMAGE}"
else
    docker build \
        --build-arg VERSION="${VERSION}" \
        -t "${IMAGE}" \
        ./app
fi

echo "Building ${IMAGE}..."

docker build \
    --build-arg VERSION="${VERSION}" \
    -t "${IMAGE}" \
    ./app

echo "Importing image into k3d..."

k3d image import "${IMAGE}" -c orders

echo "Deploying ${VERSION} to ${ENV}..."

helm upgrade --install orders-gateway \
    ./helm/orders-gateway \
    --namespace "${ENV}" \
    --values "./helm/orders-gateway/values-${ENV}.yaml" \
    --set-string image.tag="${VERSION}" \
    --wait \
    --atomic \
    --timeout 3m

kubectl rollout status deployment/app \
    -n "${ENV}" --timeout=180s

echo "Release completed successfully."