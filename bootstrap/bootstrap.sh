#!/usr/bin/env bash

set -euo pipefail

CLUSTER_NAME="orders"

rm -f /tmp/bootstrap-complete

echo "Checking Docker connectivity..."
docker info >/dev/null

if docker inspect "k3d-${CLUSTER_NAME}-server-0" >/dev/null 2>&1; then

    echo "Starting existing cluster..."
    k3d cluster start "${CLUSTER_NAME}"

else

    echo "Creating Kubernetes cluster..."

    k3d cluster create "${CLUSTER_NAME}" \
        --image rancher/k3s:v1.35.7-k3s1 \
        --servers 1 \
        --agents 2 \
        --network orders-platform-net \
        --api-port 127.0.0.1:6550 \
        --port "127.0.0.1:8080:80@loadbalancer" \
        --port "127.0.0.1:3000:30030@loadbalancer" \
        --port "127.0.0.1:9090:30090@loadbalancer" \
        --port "127.0.0.1:9093:30093@loadbalancer" \
        --k3s-arg "--disable=traefik@server:0" \
        --k3s-arg "--tls-san=k3d-orders-server-0@server:0" \
        --kubeconfig-update-default=false \
        --kubeconfig-switch-context=false \
        --wait \
        --timeout 180s

fi

echo "Generating kubeconfig..."

mkdir -p /workspace/out
umask 077

k3d kubeconfig get "${CLUSTER_NAME}" \
    > /workspace/out/kubeconfig.yaml

kubectl --kubeconfig /workspace/out/kubeconfig.yaml \
    config set-cluster k3d-orders \
    --server=https://127.0.0.1:6550

cp /workspace/out/kubeconfig.yaml "${KUBECONFIG}"

kubectl config set-cluster k3d-orders \
    --server=https://k3d-orders-server-0:6443

echo "Waiting for Kubernetes nodes..."

kubectl wait \
    --for=condition=Ready \
    nodes --all \
    --timeout=180s

kubectl get nodes

echo "Kubernetes bootstrap completed."

bash /workspace/bootstrap/install-platform.sh
bash /workspace/bootstrap/install-apps.sh
bash /workspace/bootstrap/install-monitoring.sh
bash /workspace/bootstrap/install-logging.sh

touch /tmp/bootstrap-complete

trap 'k3d cluster stop "${CLUSTER_NAME}"; exit 0' TERM INT

while true; do
    sleep 3600 &
    wait $!
done