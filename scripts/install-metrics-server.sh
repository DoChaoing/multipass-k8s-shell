#!/usr/bin/env bash

set -Eeuo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/lib.sh"
load_config

METRICS_SERVER_VERSION="${METRICS_SERVER_VERSION:-v0.9.0}"
manifest_url="https://github.com/kubernetes-sigs/metrics-server/releases/download/${METRICS_SERVER_VERSION}/components.yaml"

multipass exec "${MASTER_NAME}" -- kubectl apply -f "$manifest_url"

# kubeadm/Multipass 的 kubelet serving certificate 通常不含实例 IP SAN。
# 此参数仅适用于隔离的本地开发集群。
if ! multipass exec "${MASTER_NAME}" -- kubectl get deployment metrics-server \
  --namespace kube-system -o jsonpath='{.spec.template.spec.containers[0].args}' \
  | grep -q -- '--kubelet-insecure-tls'; then
  multipass exec "${MASTER_NAME}" -- kubectl patch deployment metrics-server \
    --namespace kube-system --type=json \
    --patch='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'
fi

multipass exec "${MASTER_NAME}" -- kubectl rollout status deployment/metrics-server \
  --namespace kube-system --timeout=300s
echo "Metrics Server ${METRICS_SERVER_VERSION} 已安装。"
