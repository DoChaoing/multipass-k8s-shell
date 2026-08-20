#!/usr/bin/env bash

set -Eeuo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/lib.sh"
load_config

multipass list
if multipass exec "${MASTER_NAME}" -- test -f /etc/kubernetes/admin.conf 2>/dev/null; then
  echo
  multipass exec "${MASTER_NAME}" -- kubectl get nodes -o wide
  echo
  multipass exec "${MASTER_NAME}" -- kubectl get pods -A
fi
