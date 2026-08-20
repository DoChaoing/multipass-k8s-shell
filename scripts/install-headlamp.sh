#!/usr/bin/env bash

set -Eeuo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/lib.sh"
load_config
require_command multipass

manifest="${ROOT_DIR}/k8s/headlamp.yaml"
multipass transfer "$manifest" "${MASTER_NAME}:/home/ubuntu/headlamp.yaml"
multipass exec "${MASTER_NAME}" -- kubectl apply -f /home/ubuntu/headlamp.yaml
multipass exec "${MASTER_NAME}" -- kubectl rollout status deployment/headlamp \
  --namespace headlamp --timeout=300s

master_ip="$(multipass info "${MASTER_NAME}" --format csv | awk -F, 'NR == 2 {print $3}')"
token="$(multipass exec "${MASTER_NAME}" -- kubectl create token headlamp-admin \
  --namespace headlamp --duration=24h)"

cat <<EOF

Headlamp 已安装。
访问地址: http://${master_ip}:30080

管理员登录 Token（24 小时有效）:
${token}

以后重新获取管理员 Token: ./scripts/headlamp-admin-token.sh
获取只读 Token: ./scripts/headlamp-token.sh
EOF
