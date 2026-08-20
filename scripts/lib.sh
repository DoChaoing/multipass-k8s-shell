#!/usr/bin/env bash

set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

load_config() {
  # shellcheck disable=SC1091
  source "${ROOT_DIR}/config.env"
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "缺少命令: $1" >&2
    exit 1
  }
}

instance_exists() {
  multipass info "$1" >/dev/null 2>&1
}

wait_for_cloud_init() {
  local instance="$1"
  echo "等待 ${instance} 启动完成..."
  local status attempts=0
  while (( attempts < 120 )); do
    status="$(multipass exec "$instance" -- cloud-init status 2>/dev/null || true)"
    case "$status" in
      "status: done"*) return 0 ;;
      "status: error"*)
        multipass exec "$instance" -- cloud-init status --long >&2 || true
        return 1
        ;;
    esac
    sleep 2
    ((attempts += 1))
  done
  echo "等待 ${instance} cloud-init 完成超时" >&2
  return 1
}
