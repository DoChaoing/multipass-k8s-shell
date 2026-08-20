#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/lib.sh"
load_config
require_command multipass
require_command curl

if [[ "${POD_CIDR}" != "10.244.0.0/16" ]]; then
  echo "当前 Flannel 清单要求 POD_CIDR=10.244.0.0/16；自定义网段需同步修改 Flannel 清单。" >&2
  exit 1
fi

if [[ -z "${K8S_MINOR}" ]]; then
  stable_version="$(curl -fsSL https://dl.k8s.io/release/stable.txt)"
  K8S_MINOR="$(cut -d. -f1,2 <<<"${stable_version}")"
fi
if [[ ! "${K8S_MINOR}" =~ ^v[0-9]+\.[0-9]+$ ]]; then
  echo "K8S_MINOR 格式错误，应类似 v1.36，当前为: ${K8S_MINOR}" >&2
  exit 1
fi

read -r -a workers <<<"${WORKER_NAMES}"
all_nodes=("${MASTER_NAME}" "${workers[@]}")

launch_node() {
  local name="$1" cpus="$2" memory="$3" disk="$4"
  if instance_exists "$name"; then
    echo "复用已有实例 ${name}"
    multipass start "$name" >/dev/null 2>&1 || true
  else
    echo "创建 ${name}: ${cpus} CPU / ${memory} 内存 / ${disk} 磁盘"
    multipass launch "${UBUNTU_IMAGE}" --name "$name" \
      --cpus "$cpus" --memory "$memory" --disk "$disk"
  fi
  wait_for_cloud_init "$name"
}

launch_node "${MASTER_NAME}" "${MASTER_CPUS}" "${MASTER_MEMORY}" "${MASTER_DISK}"
for worker in "${workers[@]}"; do
  launch_node "$worker" "${WORKER_CPUS}" "${WORKER_MEMORY}" "${WORKER_DISK}"
done

for node in "${all_nodes[@]}"; do
  echo "配置 ${node}..."
  multipass transfer "${SCRIPT_DIR}/provision-node.sh" "${node}:/home/ubuntu/provision-node.sh"
  multipass exec "$node" -- sudo bash /home/ubuntu/provision-node.sh "${K8S_MINOR}"
done

master_ip="$(multipass exec "${MASTER_NAME}" -- sh -c "hostname -I | awk '{print \$1}'")"
echo "初始化 control-plane (${master_ip})..."
if ! multipass exec "${MASTER_NAME}" -- test -f /etc/kubernetes/admin.conf; then
  multipass exec "${MASTER_NAME}" -- sudo kubeadm init \
    --apiserver-advertise-address="${master_ip}" \
    --pod-network-cidr="${POD_CIDR}" \
    --service-cidr="${SERVICE_CIDR}" \
    --node-name="${MASTER_NAME}"
fi

multipass exec "${MASTER_NAME}" -- bash -c \
  'mkdir -p "$HOME/.kube" && sudo cp /etc/kubernetes/admin.conf "$HOME/.kube/config" && sudo chown "$(id -u):$(id -g)" "$HOME/.kube/config"'

echo "安装 Flannel ${FLANNEL_VERSION}..."
multipass exec "${MASTER_NAME}" -- kubectl apply -f \
  "https://github.com/flannel-io/flannel/releases/download/${FLANNEL_VERSION}/kube-flannel.yml"

join_command="$(multipass exec "${MASTER_NAME}" -- sudo kubeadm token create --ttl 2h --print-join-command)"
for worker in "${workers[@]}"; do
  if multipass exec "$worker" -- test -f /etc/kubernetes/kubelet.conf; then
    echo "${worker} 已在集群中，跳过 join"
  else
    echo "${worker} 加入集群..."
    multipass exec "$worker" -- sudo bash -c "${join_command} --node-name ${worker}"
  fi
done

mkdir -p "${ROOT_DIR}/artifacts"
multipass transfer "${MASTER_NAME}:/home/ubuntu/.kube/config" "${ROOT_DIR}/artifacts/kubeconfig"
chmod 600 "${ROOT_DIR}/artifacts/kubeconfig"

echo "等待节点 Ready（最长约 5 分钟）..."
multipass exec "${MASTER_NAME}" -- kubectl wait --for=condition=Ready nodes --all --timeout=300s
multipass exec "${MASTER_NAME}" -- kubectl get nodes -o wide

cat <<EOF

集群搭建完成。
查看集群: ./scripts/kubectl.sh get nodes
kubeconfig: ${ROOT_DIR}/artifacts/kubeconfig
EOF
