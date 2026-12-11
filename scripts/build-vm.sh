#!/usr/bin/env bash
# Build a bootable QNX 8.0 x86_64 image for QEMU with SSH key access.
set -euo pipefail

: "${QNX_ENV:=$HOME/qnx800/qnxsdp-env.sh}"
# shellcheck disable=SC1090
source "$QNX_ENV"

target_dir=${QNX_TARGET_DIR:-$HOME/qnxprojects/targets/qemu-qnx800-x86_64}
ssh_ident=${SSH_IDENT:-$HOME/.ssh/id_ed25519.pub}
hostname=${QNX_HOSTNAME:-qnx-slam}
data_size=${QNX_DATA_SIZE:-4000}
data_inodes=${QNX_DATA_INODES:-20000}

mkdir -p "$target_dir"
cd "$target_dir"
mkdir -p local/snippets

# QNX's OpenSSH expects sshd-auth on the image. Keep the lines idempotent.
grep -qxF 'bin/sshd-auth=usr/libexec/sshd-auth' local/snippets/system_files.custom 2>/dev/null ||
  echo 'bin/sshd-auth=usr/libexec/sshd-auth' >>local/snippets/system_files.custom
grep -qxF '[type=link] /usr/libexec/sshd-auth=/system/bin/sshd-auth' local/snippets/ifs_files.custom 2>/dev/null ||
  echo '[type=link] /usr/libexec/sshd-auth=/system/bin/sshd-auth' >>local/snippets/ifs_files.custom

mkqnximage --type=qemu --arch=x86_64 \
  --hostname="$hostname" \
  --ssh-ident="$ssh_ident" \
  --data-size="$data_size" \
  --data-inodes="$data_inodes" \
  "$@"

echo "image ready in $target_dir"
echo "boot headless: (cd $target_dir && mkqnximage --run=-h)"
echo "boot console:  (cd $target_dir && mkqnximage --run)"
