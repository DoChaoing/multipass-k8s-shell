#!/usr/bin/env bash

set -Eeuo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/lib.sh"
load_config
exec multipass exec "${MASTER_NAME}" -- kubectl create token headlamp-viewer \
  --namespace headlamp --duration=24h
