#!/usr/bin/env bash

set -Eeuo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/lib.sh"
load_config
read -r -a workers <<<"${WORKER_NAMES}"
nodes=("${MASTER_NAME}" "${workers[@]}")

if [[ "${1:-}" != "--yes" ]]; then
  echo "将删除 Multipass 实例: ${nodes[*]}"
  read -r -p "确认删除？[y/N] " answer
  [[ "${answer}" =~ ^[Yy]$ ]] || exit 0
fi

for node in "${nodes[@]}"; do
  if instance_exists "$node"; then
    multipass delete "$node"
  fi
done
multipass purge
echo "集群实例已删除；artifacts/ 中的本地 kubeconfig 保留。"
