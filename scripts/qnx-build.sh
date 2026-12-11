#!/usr/bin/env bash
# Cross-compile the QNX binary. Run from the repository root.
set -euo pipefail

: "${QNX_ENV:=$HOME/qnx800/qnxsdp-env.sh}"
# shellcheck disable=SC1090
source "$QNX_ENV"

exec cargo build --release --target x86_64-pc-qnx \
  -Zbuild-std=std,panic_abort "$@"
