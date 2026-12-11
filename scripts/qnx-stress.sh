#!/usr/bin/env bash
# Run the QNX SLAM loop under a CPU hog, with or without SCHED_FIFO.
#
# Environment:
#   FIFO=1|0          request SCHED_FIFO on the SLAM process (default 1)
#   PRIORITY=20       SLAM priority; the hog stays at the default 10
#   HOG_THREADS=4     busy-spin threads
#   HOG_SECONDS=60    hog lifetime
#   FRAMES=300        SLAM frames
set -euo pipefail

cd "$(dirname "$0")/.."

: "${QNX_ENV:=$HOME/qnx800/qnxsdp-env.sh}"
# shellcheck disable=SC1090
source "$QNX_ENV"

target_dir=${QNX_TARGET_DIR:-$HOME/qnxprojects/targets/qemu-qnx800-x86_64}
ip=${QNX_HOST_IP:-127.0.0.1}
port=${QNX_PORT:-2222}
key=${SSH_KEY:-$HOME/.ssh/id_ed25519}
known_hosts=${QNX_KNOWN_HOSTS:-$target_dir/local/known_hosts}
slam=target/x86_64-pc-qnx/release/qnx-slam
hog=target/x86_64-pc-qnx/release/qnx-hog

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

for bin in "$slam" "$hog"; do
  if [ ! -x "$bin" ]; then
    echo "missing $bin: run scripts/qnx-build.sh first" >&2
    exit 1
  fi
done

ntox86_64-strip -o /tmp/qnx-slam "$slam"
ntox86_64-strip -o /tmp/qnx-hog "$hog"
ssh "${ssh_opts[@]}" "root@$ip" "mkdir -p /data/home/root/bin"
scp -q "${scp_opts[@]}" /tmp/qnx-slam /tmp/qnx-hog "root@$ip:/data/home/root/bin/"

ssh "${ssh_opts[@]}" "root@$ip" \
  "cd /data/home/root/bin && ./qnx-hog ${HOG_THREADS:-4} ${HOG_SECONDS:-60}" \
  >/dev/null 2>&1 &
hog_ssh=$!
sleep 2

fifo_args=()
if [ "${FIFO:-1}" = 1 ]; then
  fifo_args=(--sched-fifo --priority "${PRIORITY:-20}")
fi

set +e
QNX_HOST_IP="$ip" QNX_PORT="$port" QNX_TARGET_DIR="$target_dir" \
  scripts/qnx-run.sh "$slam" \
  --data /data/euroc/V1_01_easy \
  --max-frames "${FRAMES:-300}" \
  --pace timestamps \
  --scale 0.5 \
  --keypoints 400 \
  "${fifo_args[@]}" \
  --trajectory-out /data/traj-stress-qnx.txt \
  --latency-out /data/latency-stress-qnx.csv
rc=$?
set -e

kill "$hog_ssh" 2>/dev/null || true
ssh "${ssh_opts[@]}" "root@$ip" "slay -f qnx-hog" 2>/dev/null || true
exit "$rc"
