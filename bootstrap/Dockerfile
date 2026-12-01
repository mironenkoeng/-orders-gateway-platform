FROM docker:29.2.1-cli

ARG TARGETARCH
ARG K3D_VERSION=v5.9.0
ARG KUBECTL_VERSION=v1.35.7
ARG HELM_VERSION=v3.19.0

RUN apk add --no-cache \
    bash \
    curl \
    ca-certificates

RUN curl -fsSL \
    "https://github.com/k3d-io/k3d/releases/download/${K3D_VERSION}/k3d-linux-${TARGETARCH}" \
    -o /usr/local/bin/k3d \
    && chmod +x /usr/local/bin/k3d

RUN curl -fsSL \
    "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/${TARGETARCH}/kubectl" \
    -o /usr/local/bin/kubectl \
    && chmod +x /usr/local/bin/kubectl

RUN curl -fsSL \
    "https://get.helm.sh/helm-${HELM_VERSION}-linux-${TARGETARCH}.tar.gz" \
    | tar -xz -C /tmp \
    && mv /tmp/linux-${TARGETARCH}/helm /usr/local/bin/helm \
    && rm -rf /tmp/linux-${TARGETARCH}

ENV KUBECONFIG=/tmp/kubeconfig.yaml

ENTRYPOINT ["bash", "/workspace/bootstrap/bootstrap.sh"]