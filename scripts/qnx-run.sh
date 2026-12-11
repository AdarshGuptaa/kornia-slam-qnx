#!/usr/bin/env bash
# Copy a binary to the QNX VM and run it there over SSH.
#
# Used as a cargo runner and standalone:
#   scripts/qnx-run.sh target/x86_64-pc-qnx/release/qnx-slam --data ... --max-frames 200
#
# Environment:
#   QNX_TARGET_DIR  mkqnximage target directory
#   QNX_HOST_IP     target address; default: mkqnximage --getip
#   QNX_USER        SSH user (default root)
#   QNX_REMOTE_DIR  where binaries go on the target (default /data/home/$QNX_USER/bin)
#   SSH_KEY         private key (default ~/.ssh/id_ed25519)
set -euo pipefail

: "${QNX_ENV:=$HOME/qnx800/qnxsdp-env.sh}"
# shellcheck disable=SC1090
source "$QNX_ENV"

bin=$1
shift || true
target_dir=${QNX_TARGET_DIR:-$HOME/qnxprojects/targets/qemu-qnx800-x86_64}
ip=${QNX_HOST_IP:-$(cd "$target_dir" && mkqnximage --getip 2>/dev/null | tail -n1 || true)}
if [ -z "$ip" ]; then
  echo "qnx-run: can't find the target IP (is the VM running? set QNX_HOST_IP to skip)" >&2
  exit 1
fi

user=${QNX_USER:-root}
remote_dir=${QNX_REMOTE_DIR:-/data/home/$user/bin}
ssh_key=${SSH_KEY:-$HOME/.ssh/id_ed25519}
port=${QNX_PORT:-22}
known_hosts=${QNX_KNOWN_HOSTS:-$target_dir/local/known_hosts}
ssh_opts=(
  -o BatchMode=yes
  -o ConnectTimeout=5
  -o StrictHostKeyChecking=accept-new
  -o UserKnownHostsFile="$known_hosts"
  -i "$ssh_key"
  -p "$port"
)
scp_opts=(
  -o BatchMode=yes
  -o ConnectTimeout=5
  -o StrictHostKeyChecking=accept-new
  -o UserKnownHostsFile="$known_hosts"
  -i "$ssh_key"
  -P "$port"
)

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
name=$(basename "$bin")
ntox86_64-strip -o "$tmp/$name" "$bin" 2>/dev/null || cp "$bin" "$tmp/$name"

ssh "${ssh_opts[@]}" "$user@$ip" "mkdir -p $remote_dir; rm -f $remote_dir/$name"
scp -q "${scp_opts[@]}" "$tmp/$name" "$user@$ip:$remote_dir/$name"
args=
if [ "$#" -gt 0 ]; then
  args=$(printf ' %q' "$@")
fi
exec ssh "${ssh_opts[@]}" "$user@$ip" "cd $remote_dir && ./$name$args"
