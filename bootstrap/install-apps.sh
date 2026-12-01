#!/usr/bin/env bash

set -euo pipefail

cd /workspace

declare -A IMPORTED=()

for ENV in dev staging prod; do

    VERSION="v1.0.0"

    EXISTING_IMAGE=$(kubectl get deployment app \
        -n "${ENV}" \
        --ignore-not-found \
        -o jsonpath='{.spec.template.spec.containers[0].image}')

    if [[ -n "${EXISTING_IMAGE}" ]]; then
        VERSION="${EXISTING_IMAGE##*:}"
    fi

    IMAGE="orders-gateway:${VERSION}"

    if ! docker image inspect "${IMAGE}" >/dev/null 2>&1; then
        if [[ "${VERSION}" != "v1.0.0" ]]; then
            echo "Missing previously released image: ${IMAGE}"
            exit 1
        fi

        docker build \
            --build-arg VERSION="${VERSION}" \
            -t "${IMAGE}" \
            ./app
    fi

    if [[ -z "${IMPORTED[$IMAGE]:-}" ]]; then
        k3d image import "${IMAGE}" -c orders
        IMPORTED[$IMAGE]=1
    fi

    echo "Deploying ${ENV}: ${VERSION}"

    helm upgrade --install orders-gateway \
        ./helm/orders-gateway \
        --namespace "${ENV}" \
        --create-namespace \
        --values "./helm/orders-gateway/values-${ENV}.yaml" \
        --set-string image.tag="${VERSION}" \
        --wait \
        --atomic \
        --timeout 3m

done

echo "All environments deployed."