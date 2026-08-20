#!/usr/bin/env bash

set -Eeuo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/lib.sh"
load_config

echo "将删除 Headlamp、headlamp 命名空间及其只读权限绑定。"
read -r -p "确认卸载？[y/N] " answer
[[ "$answer" =~ ^[Yy]$ ]] || exit 0

multipass exec "${MASTER_NAME}" -- kubectl delete -f /home/ubuntu/headlamp.yaml \
  --ignore-not-found
