#!/usr/bin/env bash
# Build/deploy/run the QNX message-passing microbenchmark.
#
# Environment:
#   QNX_HOST_IP  target address (default 127.0.0.1)
#   QNX_PORT     SSH port (default 2222)
#   ITERS        send/receive iterations (default 10000)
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
bin=target/x86_64-pc-qnx/release/qnx-msg

if [ ! -x "$bin" ]; then
  echo "qnx-msg not built: run scripts/qnx-build.sh first" >&2
  exit 1
fi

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

ntox86_64-strip -o /tmp/qnx-msg "$bin"
ssh "${ssh_opts[@]}" "root@$ip" \
  "mkdir -p /data/home/root/bin; rm -f /data/home/root/bin/qnx-msg"
scp -q "${scp_opts[@]}" /tmp/qnx-msg "root@$ip:/data/home/root/bin/"
exec ssh "${ssh_opts[@]}" "root@$ip" \
  "cd /data/home/root/bin && ./qnx-msg ${ITERS:-10000}"
