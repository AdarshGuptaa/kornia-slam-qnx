#!/usr/bin/env bash
# Run the QNX binary and draw its telemetry in Rerun on this host.
#
# The QNX target stays headless. The SSH stdout is the telemetry link; the
# Python bridge is the operator station.
#
# Environment:
#   QNX_HOST_IP     target address (default 127.0.0.1 for the Docker VM)
#   QNX_PORT        SSH port (default 2222 for the Docker VM)
#   MAX_FRAMES      frames to process (default 300)
#   RATE            replay rate (default 25)
#   DRY_RUN=1       parse telemetry without Rerun
#   NO_SPAWN=1      use Rerun without spawning a viewer
set -euo pipefail

cd "$(dirname "$0")/.."

: "${QNX_ENV:=$HOME/qnx800/qnxsdp-env.sh}"
# shellcheck disable=SC1090
source "$QNX_ENV"

target_dir=${QNX_TARGET_DIR:-$HOME/qnxprojects/targets/qemu-qnx800-x86_64}
ip=${QNX_HOST_IP:-127.0.0.1}
port=${QNX_PORT:-2222}
key=${SSH_KEY:-$HOME/.ssh/id_ed25519}
bin=target/x86_64-pc-qnx/release/qnx-slam
remote=/data/home/root/bin/qnx-slam
known_hosts=${QNX_KNOWN_HOSTS:-$target_dir/local/known_hosts}

ssh_opts=(
  -o BatchMode=yes
  -o ConnectTimeout=5
  -o StrictHostKeyChecking=accept-new
  -o UserKnownHostsFile="$known_hosts"
  -i "$key"
  -p "$port"
)
scp_opts=(
  -o BatchMode=yes
  -o ConnectTimeout=5
  -o StrictHostKeyChecking=accept-new
  -o UserKnownHostsFile="$known_hosts"
  -i "$key"
  -P "$port"
)

if [ ! -x "$bin" ]; then
  echo "qnx-slam not built: run scripts/qnx-build.sh first" >&2
  exit 1
fi

ntox86_64-strip -o /tmp/qnx-slam "$bin"
ssh "${ssh_opts[@]}" "root@$ip" "mkdir -p /data/home/root/bin"
scp -q "${scp_opts[@]}" /tmp/qnx-slam "root@$ip:$remote"

bridge_args=(--data data/euroc/V1_01_easy)
if [ "${DRY_RUN:-0}" = 1 ]; then
  bridge_args+=(--dry-run --no-images)
fi
if [ "${NO_SPAWN:-0}" = 1 ]; then
  bridge_args+=(--no-spawn)
fi

ssh "${ssh_opts[@]}" "root@$ip" \
  "cd /data/home/root/bin && ./qnx-slam \
     --data /data/euroc/V1_01_easy \
     --max-frames ${MAX_FRAMES:-300} \
     --pace timestamps \
     --scale 0.5 \
     --keypoints 400 \
     --sched-fifo \
     --mlockall \
     --telemetry \
     --telemetry-keypoints \
     --telemetry-map" \
  | .venv/bin/python tools/rerun_bridge.py "${bridge_args[@]}"
