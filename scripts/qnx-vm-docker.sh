#!/usr/bin/env bash
# Boot the QNX image through a QEMU container. No root, no libvirt bridge.
# KVM is passed through and the vCPUs are pinned to QNX_VM_CPUSET.
#
# Environment:
#   QNX_TARGET_DIR  mkqnximage target directory
#   QNX_VM_CPUSET   host CPUs for QEMU (default 4-11)
#   QNX_SSH_PORT    host port forwarded to the target's 22 (default 2222)
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
target_dir=${QNX_TARGET_DIR:-$HOME/qnxprojects/targets/qemu-qnx800-x86_64}
cpuset=${QNX_VM_CPUSET:-4-11}
port=${QNX_SSH_PORT:-2222}

if ! docker image inspect qnx-qemu >/dev/null 2>&1; then
  docker build -t qnx-qemu "$here/qemu-docker"
fi

docker rm -f qnx-vm >/dev/null 2>&1 || true

kvm_args=(-cpu max)
if [ -w /dev/kvm ]; then
  kvm_gid=$(getent group kvm | cut -d: -f3)
  kvm_args=(-enable-kvm -cpu host)
  group_args=(--group-add "$kvm_gid" --device /dev/kvm)
else
  group_args=()
fi

docker run -d --name qnx-vm \
  --user "$(id -u):$(id -g)" \
  "${group_args[@]}" \
  --network host \
  --cpuset-cpus="$cpuset" \
  -v "$target_dir:/qnx" \
  -w /qnx \
  qnx-qemu \
  -smp 4 -m 2G "${kvm_args[@]}" \
  -drive file=output/disk-qemu.vmdk,if=ide,id=drv0 \
  -netdev "user,id=net0,hostfwd=tcp::${port}-:22" \
  -device virtio-net-pci,netdev=net0,mac=52:54:00:06:39:e4 \
  -kernel output/ifs.bin \
  -display none \
  -serial file:output/qemu.out \
  -object rng-random,filename=/dev/urandom,id=rng0 \
  -device virtio-rng-pci,rng=rng0

echo "QNX VM starting in container qnx-vm"
echo "serial log: $target_dir/output/qemu.out"
echo "ssh -p $port root@127.0.0.1"
echo "stop: docker stop qnx-vm"
