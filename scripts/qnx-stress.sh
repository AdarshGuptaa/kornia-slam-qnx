#!/usr/bin/env bash
# Run the QNX SLAM loop under a CPU hog, with or without SCHED_FIFO.
#
# Each run keeps its own latency/trajectory files on the target and copies
# them under bench/runs/qnx-stress/fifo-<0|1>/ on the host.
#
# Environment:
#   FIFO=1|0          request SCHED_FIFO on the SLAM process (default 1)
#   PRIORITY=20       SLAM priority; the hog runs SCHED_RR 10
#   HOG_THREADS=4     busy-spin threads
#   FRAMES=300        SLAM frames
#   RUN_ID=...        artifact directory suffix (default timestamp)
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
fifo=${FIFO:-1}
tag="fifo${fifo}"
run_id=${RUN_ID:-$(date +%Y%m%d-%H%M%S)}
out_dir="bench/runs/qnx-stress/${tag}-${run_id}"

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

mkdir -p "$out_dir"
ntox86_64-strip -o /tmp/qnx-slam "$slam"
ntox86_64-strip -o /tmp/qnx-hog "$hog"
ssh "${ssh_opts[@]}" "root@$ip" \
  "mkdir -p /data/home/root/bin; rm -f /data/home/root/bin/qnx-slam /data/home/root/bin/qnx-hog"
scp -q "${scp_opts[@]}" /tmp/qnx-slam /tmp/qnx-hog "root@$ip:/data/home/root/bin/"

hog_ssh=
cleanup() {
  if [ -n "${hog_ssh:-}" ]; then
    kill "$hog_ssh" 2>/dev/null || true
  fi
  ssh "${ssh_opts[@]}" "root@$ip" "slay -f qnx-hog" 2>/dev/null || true
}
trap cleanup EXIT

# Infinite hog; the trap kills it even if the SLAM run fails.
ssh "${ssh_opts[@]}" "root@$ip" \
  "cd /data/home/root/bin && ./qnx-hog ${HOG_THREADS:-4} 0" \
  >/dev/null 2>&1 &
hog_ssh=$!
sleep 2

if ! hog_pidin=$(ssh "${ssh_opts[@]}" "root@$ip" "pidin | grep qnx-hog | grep -v grep"); then
  echo "qnx-hog is not running; refusing to record an unloaded stress result" >&2
  exit 1
fi
if [ -z "$hog_pidin" ]; then
  echo "qnx-hog is not running; refusing to record an unloaded stress result" >&2
  exit 1
fi
printf '%s\n' "$hog_pidin" >"$out_dir/pidin.txt"

fifo_args=()
if [ "$fifo" = 1 ]; then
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
  --mlockall \
  "${fifo_args[@]}" \
  --trajectory-out "/data/traj-stress-${tag}.txt" \
  --latency-out "/data/latency-stress-${tag}.csv" \
  2>&1 | tee "$out_dir/run.txt"
rc=${PIPESTATUS[0]}
set -e

scp -q "${scp_opts[@]}" \
  "root@$ip:/data/latency-stress-${tag}.csv" "$out_dir/latency.csv"
scp -q "${scp_opts[@]}" \
  "root@$ip:/data/traj-stress-${tag}.txt" "$out_dir/traj.txt"

{
  echo "date=$(date -Is)"
  echo "fifo=$fifo"
  if [ "$fifo" = 1 ]; then
    echo "priority=${PRIORITY:-20}"
  else
    echo "priority=n/a"
  fi
  echo "hog_threads=${HOG_THREADS:-4}"
  echo "hog_policy=SCHED_RR"
  echo "mlockall=1"
  echo "frames=${FRAMES:-300}"
  echo "pace=timestamps"
  echo "rc=$rc"
} >"$out_dir/meta.txt"

exit "$rc"
