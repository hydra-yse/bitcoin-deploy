#!/usr/bin/env bash
set -xeu
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

read_hostname() {
  local base_name=$1
  cat $ROOT_DIR/tor/data/${base_name}/hostname
}
