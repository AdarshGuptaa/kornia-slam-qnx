# Linux VM parity runs

Same `qnx-qemu` container as the QNX target: QEMU 7.2.22, KVM, 4 vCPU, 2 GB,
`-cpu host`, cpuset `4-11`. Guest: Ubuntu 24.04.5 minimal cloud image, kernel
6.8.0-155. The dataset is copied inside the guest.

## Build the guest

```bash
mkdir -p /tmp/opencode/linux-vm && cd /tmp/opencode/linux-vm
curl -LO https://cloud-images.ubuntu.com/minimal/releases/noble/release/ubuntu-24.04-minimal-cloudimg-amd64.img
mv ubuntu-24.04-minimal-cloudimg-amd64.img noble.img

# qemu-img is not in qnx-qemu; install it once in a throwaway container
docker run --rm -v "$PWD":/vm --entrypoint bash qnx-qemu -c \
  'apt-get update -qq && apt-get install -y -qq qemu-utils >/dev/null && qemu-img resize /vm/noble.img 12G'
```

Cloud-init seed (`meta-data` + `user-data` with the host SSH key), then:

```bash
docker run --rm -v "$PWD":/vm --entrypoint bash qnx-qemu -c \
  'apt-get update -qq && apt-get install -y -qq genisoimage >/dev/null && \
   genisoimage -quiet -output /vm/seed.iso -volid cidata -joliet -rock /vm/seed'
```

## Boot

```bash
docker rm -f linux-vm
docker run -d --name linux-vm \
  --user "$(id -u):$(id -g)" --group-add "$(getent group kvm | cut -d: -f3)" \
  --device /dev/kvm --network host --cpuset-cpus=4-11 \
  -v /tmp/opencode/linux-vm:/vm -w /vm qnx-qemu \
  -smp 4 -m 2G -enable-kvm -cpu host \
  -drive file=noble.img,if=virtio,format=qcow2 \
  -drive file=seed.iso,if=virtio,format=raw,media=cdrom \
  -netdev user,id=net0,hostfwd=tcp::2223-:22 \
  -device virtio-net-pci,netdev=net0,mac=52:54:00:12:34:56 \
  -display none -serial file:console.log \
  -object rng-random,filename=/dev/urandom,id=rng0 -device virtio-rng-pci,rng=rng0
```

Copy the binary and dataset (tar stream avoids 20k scp round trips):

```bash
scp -P 2223 -i ~/.ssh/id_ed25519 target/release/qnx-slam bench@127.0.0.1:/home/bench/
tar -C data/euroc -cf - V1_01_easy | \
  ssh -p 2223 bench@127.0.0.1 'tar -C /data/euroc -xf -'
```

## Run

```bash
ssh -p 2223 bench@127.0.0.1 'sudo /home/bench/qnx-slam \
  --data /data/euroc/V1_01_easy --max-frames 0 --pace timestamps \
  --scale 0.5 --keypoints 400 --sched-fifo --priority 10 --mlockall \
  --trajectory-out /data/traj.txt --latency-out /data/latency.csv'
```

Fixed 25/30 Hz: replace `--pace timestamps` with `--pace fixed --rate 25` or
`30`. The CFS run omits `--sched-fifo --priority 10`.

CPU-hog pair, matching the QNX stress setup (`qnx-hog` builds for Linux too;
both pairs use `mlockall`):

```bash
scp -P 2223 target/release/qnx-hog bench@127.0.0.1:/home/bench/
ssh -p 2223 bench@127.0.0.1 '
  sudo qnx-hog 4 0 >/dev/null 2>&1 &
  sleep 2
  sudo /home/bench/qnx-slam --data /data/euroc/V1_01_easy --max-frames 300 \
    --pace timestamps --scale 0.5 --keypoints 400 \
    --sched-fifo --priority 20 --mlockall \
    --trajectory-out /data/traj.txt --latency-out /data/latency.csv
  sudo pkill -x qnx-hog'
```

Stop the QNX VM while measuring so both guests see the same idle host.

| Run | Mode | Scheduler | Missed | p50 work | p99 work |
|---|---|---|---:|---:|---:|
| `native-fifo` | native 20 Hz | FIFO 10 | 0 / 2912 | 22.9 ms | 32.6 ms |
| `native-cfs` | native 20 Hz | CFS | 0 / 2912 | 22.5 ms | 34.5 ms |
| `fixed25-fifo` | fixed 25 Hz | FIFO 10 | 0 / 2912 | 21.9 ms | 32.7 ms |
| `fixed30-fifo` | fixed 30 Hz | FIFO 10 | 29 / 2912 | 20.9 ms | 32.6 ms |
| `stress-fifo20` | native 20 Hz + 4 hogs | FIFO 20 | 17 / 300 | 19.2 ms | 29.8 ms |
| `stress-nofifo` | native 20 Hz + 4 hogs | CFS | 299 / 300 | 21.2 ms | 979.4 ms |

All four full-sequence runs produced the same trajectory (`md5 d1b0709…`),
ATE SE(3) 1.282 m, RPE1 0.414 m / 1.56°, RPE10 2.378 m / 4.46°.
