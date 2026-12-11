#!/usr/bin/env bash
# Boot the QNX QEMU image without root, using QEMU user-mode networking.
# This is the fallback when the host has no libvirt/bridge setup. SSH is
# forwarded to localhost:2222.
#
# Environment:
#   QNX_TARGET_DIR  mkqnximage target directory
#   QEMU_BIN        qemu-system-x86_64 (default: PATH)
#   QNX_SSH_PORT    host port forwarded to the target's 22 (default 2222)
#   QNX_VM_CPUS     vCPUs (default 4)
#   QNX_VM_RAM      memory (default 2G)
#   QNX_VM_KVM      1 = try KVM, 0 = TCG (default 1)
set -euo pipefail

target_dir=${QNX_TARGET_DIR:-$HOME/qnxprojects/targets/qemu-qnx800-x86_64}
qemu=${QEMU_BIN:-qemu-system-x86_64}
port=${QNX_SSH_PORT:-2222}
cpus=${QNX_VM_CPUS:-4}
ram=${QNX_VM_RAM:-2G}

cd "$target_dir"
rm -f output/qemu.out

args=(
  -smp "$cpus"
  -m "$ram"
  -drive file=output/disk-qemu.vmdk,if=ide,id=drv0
  -netdev "user,id=net0,hostfwd=tcp::${port}-:22"
  -device virtio-net-pci,netdev=net0,mac=52:54:00:06:39:e4
  -kernel output/ifs.bin
  -display none
  -serial file:output/qemu.out
  -object rng-random,filename=/dev/urandom,id=rng0
  -device virtio-rng-pci,rng=rng0
  -daemonize
  -pidfile output/qemu.pid
)

if [ "${QNX_VM_KVM:-1}" = 1 ] && [ -w /dev/kvm ]; then
  args=(-enable-kvm -cpu host "${args[@]}")
else
  args=(-cpu max "${args[@]}")
fi

"$qemu" "${args[@]}"

echo "QNX VM starting; log: $target_dir/output/qemu.out"
echo "ssh -p $port root@127.0.0.1"
