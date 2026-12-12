# Results

All numbers come from this repository's runner. The machine-readable table is
[`../bench/results.csv`](../bench/results.csv); message-passing numbers are in
[`../bench/qnx-msg.csv`](../bench/qnx-msg.csv). Raw runs are under
[`../bench/runs/`](../bench/runs/).

![Rerun telemetry from the QNX run](img/rerun-demo.jpg)

Rerun 0.29.2 on the Linux host, fed by the QNX runner over SSH: map points,
camera trajectory, the current EuRoC frame with ORB keypoints, and timing.

## Methodology

EuRoC cam0 is a **20 Hz** stream: the `data.csv` timestamps are 50 ms apart
(2911 of 2911 deltas round to 50 ms in `V1_01_easy`).

- **Native mode:** `--pace timestamps` sleeps until each frame's source time.
  The budget is the source period, 50 ms.
- **Stress mode:** `--pace fixed --rate 25/30` feeds frames faster than the
  sensor (1.25× / 1.5×). The budget is 40 / 33.3 ms.
- **`work_ms`** is time after the scheduled point: decode + track + write.
  It excludes schedule backlog.
- **`lateness_ms`** is output time minus scheduled arrival. It includes
  backlog.
- **`missed`** counts frames whose lateness exceeds one period, plus frames
  that fail to decode or process. Failures enter lateness, not work, stats.
- **`proc_misses`** counts frames whose estimator time alone exceeds the
  period.
- Accuracy is ATE after SE(3) alignment, Sim(3), tracked percentage, and RPE.

The QNX target is QNX SDP 8.0.0 (image build 2026-10-30) in QEMU 7.2.22, KVM,
4 vCPU, 2 GB RAM, vCPUs pinned to host CPUs 4–11. The runner uses
`SCHED_FIFO` priority 10, `mlockall`, and runs as root. Bare-metal Linux is
kept as a hardware reference (CFS, `mlockall`).

A second Linux guest uses the same `qnx-qemu` container, QEMU 7.2.22, `-smp 4`,
`-m 2G`, `-cpu host`, cpuset 4–11, `SCHED_FIFO` 10, and `mlockall`. It runs
Ubuntu 24.04.5 (kernel 6.8.0-155) with the dataset copied inside, matching the
QNX vCPU/RAM/pinning/scheduler setup. QNX still uses an IDE disk; the Linux
guest uses virtio. The same-VM pair is the primary OS comparison; bare-metal
Linux is a hardware reference.

## Native 20 Hz, full sequence

EuRoC `V1_01_easy`, all 2912 frames, `--scale 0.5 --keypoints 400`.

| Platform | Missed | p50 work | p95 work | p99 work | max work | p50 late | p99 late | max late | p50 proc | p99 proc |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Linux bare metal | 2 / 2912 | 25.0 ms | 33.3 ms | 37.2 ms | 54.8 ms | 25.1 ms | 37.4 ms | 54.9 ms | 20.6 ms | 32.3 ms |
| QNX QEMU, FIFO 10 (warm) | 12 / 2912 | 30.5 ms | 41.9 ms | 46.5 ms | 116.5 ms | 31.1 ms | 47.4 ms | 117.1 ms | 24.2 ms | 40.7 ms |
| QNX QEMU, FIFO 10 (cold repeat) | 128 / 2912 | 30.9 ms | 44.7 ms | 57.1 ms | 153.4 ms | 31.8 ms | 83.2 ms | 154.2 ms | 24.6 ms | 43.3 ms |
| QNX QEMU, FIFO 10 (warm repeat) | 17 / 2912 | 31.6 ms | 42.0 ms | 46.9 ms | 59.7 ms | 32.6 ms | 47.9 ms | 60.7 ms | 25.6 ms | 41.3 ms |
| Linux QEMU, FIFO 10 | 0 / 2912 | 22.9 ms | 29.9 ms | 32.6 ms | 39.5 ms | 23.0 ms | 32.7 ms | 39.6 ms | 19.1 ms | 28.3 ms |
| Linux QEMU, CFS | 0 / 2912 | 22.5 ms | 30.5 ms | 34.5 ms | 43.3 ms | 22.7 ms | 34.6 ms | 43.4 ms | 19.2 ms | 30.5 ms |

At the native 20 Hz cadence, QNX meets the 50 ms end-to-end budget on 99.6 %
of frames in the first warm run. Its median work is stable across repeats
(30.5–31.6 ms), but the deadline tail is not: warm runs miss 12 and 17 frames,
while a cold-cache run misses 128. The cold run’s decode p99 rose from 8.1 to
20.8 ms, and its lateness p99 from 47.9 to 83.2 ms. The QNX disk is IDE; this
is the main cold-start penalty. In the identical VM, Linux meets every 20 Hz
deadline with 7.6 ms more median headroom.

## Fixed-rate stress, full sequence

No late-frame dropping. When work overruns the fixed schedule, lateness can
catch up for a while and then re-accumulate, so the `late` tail can be seconds
even when per-frame work is tens of milliseconds. `proc_misses` isolates
estimator cost.

| Platform | Rate | Missed | Proc misses | p50 work | p99 work | p50 late | p99 late | max late | ATE SE(3) | Tracked |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Linux | 25 Hz | 221 / 2912 | 50 | 24.2 ms | 48.9 ms | 24.4 ms | 351.9 ms | 378.7 ms | 1.467 m | 95.57 % |
| Linux | 30 Hz | 41 / 2912 | 6 | 22.6 ms | 34.0 ms | 22.7 ms | 34.2 ms | 74.5 ms | 1.262 m | 95.57 % |
| Linux QEMU | 25 Hz | 0 / 2912 | 0 | 21.9 ms | 32.7 ms | 22.0 ms | 32.9 ms | 38.7 ms | 1.282 m | 95.57 % |
| Linux QEMU | 30 Hz | 29 / 2912 | 7 | 20.9 ms | 32.6 ms | 21.0 ms | 33.3 ms | 39.0 ms | 1.282 m | 95.57 % |
| QNX | 25 Hz | 290 / 2912 | 33 | 31.0 ms | 45.4 ms | 31.4 ms | 59.5 ms | 70.8 ms | 1.414 m | 94.99 % |
| QNX | 30 Hz | 2401 / 2912 | 946 | 34.2 ms | 82.1 ms | 222.2 ms | 18,507.7 ms | 18,943.6 ms | 1.374 m | 95.50 % |
| QNX | 30 Hz, drop late | 124 / 296 | 20 | 28.5 ms | 42.6 ms | 30.6 ms | 68.5 ms | 74.9 ms | — | — |

The QNX 30 Hz no-drop run is a schedule-backlog failure: median work is
34.2 ms against a 33.3 ms budget, but median lateness is 222 ms and the tail is
~19 s. It is not a per-frame 34 ms result. With `--drop-late`, 4 frames were
dropped and the tail stays under 75 ms, but the fixed schedule still leaves
124 of 296 processed frames more than one period late.

In the identical VM, Linux keeps 25 Hz and 30 Hz mostly on schedule: 0 and 29
missed frames. The Linux QEMU rows used `SCHED_FIFO` 10; the CFS native row is
in the native table. QNX’s 25/30 Hz rows use the same estimator and workload,
but an earlier runner revision whose timing-metric changes do not affect
successful-frame work. All full-sequence fixed-rate rows are single runs; the
native 20 Hz QNX case has three repeats. The gap is primarily the guest
OS/scheduler; IDE vs virtio disk and the guest kernel remain as disclosed
differences.

## Why QNX trails Linux in this VM

The gap is not one thing. The measured split at native 20 Hz:

| Component | QNX warm runs | Linux QEMU |
|---|---:|---:|
| Decode p50 | 3.0–3.2 ms | 1.2 ms |
| Decode p99, warm / cold | 8.1 / 20.8 ms | 3.4 ms |
| Estimator + tracking p50 | 24.2–25.6 ms | 19.1 ms |
| Work p50 | 30.5–31.6 ms | 22.9 ms |
| Work p99 | 46.5–46.9 ms | 32.6 ms |

- **Decode:** QNX uses an IDE disk; Linux uses virtio. That explains most of
  the decode gap and the cold-cache p99 blow-up.
- **Estimator:** the remaining ~5 ms is QNX thread/syscall/microkernel overhead
  plus the `atomic-wait` spin fallback used by faer’s worker pool. The fallback
  burns CPU instead of parking idle workers.
- **Tail:** median work is stable across QNX repeats; deadline misses are
  driven by the tail. The first warm run missed 12, a warm repeat 17, and a
  cold-cache run 128.

The 25 Hz and 30 Hz stress rows are a separate effect. At 25 Hz the QNX p50
work (31 ms) fits the 40 ms budget, but the tail exceeds it and the no-drop
schedule accumulates misses. At 30 Hz the QNX p50 work (34.2 ms) already
exceeds the 33.3 ms budget, so 2401/2912 late is a growing backlog, not a
per-frame 34 ms result.

The CPU-hog pair shows the opposite direction: QNX FIFO 20 misses 3/300 while
Linux FIFO 20 misses 17/300. QNX’s scheduler is not the weakness; baseline
worker throughput and disk I/O are.

These attributions come from the decode/process split, not an isolated CPU or
I/O profile. The next experiments would be a virtio QNX disk and a blocking
`atomic-wait` backend.

## QNX memory and telemetry, 300 frames

| Experiment | Missed | p50 work | p99 work | p50 late | p99 late | max late | p99 proc |
|---|---:|---:|---:|---:|---:|---:|---:|
| Baseline + mlockall | 2 / 300 | 31.3 ms | 46.3 ms | 31.9 ms | 48.4 ms | 81.3 ms | 38.2 ms |
| No mlockall | 0 / 300 | 30.1 ms | 45.9 ms | 30.4 ms | 46.3 ms | 47.3 ms | 38.8 ms |
| Telemetry on | 0 / 300 | 30.2 ms | 42.6 ms | 30.6 ms | 43.1 ms | 47.4 ms | 37.7 ms |

## Scheduling stress, 300 frames

Native 20 Hz; four busy-spin threads at `SCHED_RR` 10.

| Experiment | Missed | p50 work | p99 work | p50 late | p99 late | max late | p99 proc |
|---|---:|---:|---:|---:|---:|---:|---:|
| QNX, `SCHED_FIFO` 20 | 3 / 300 | 30.4 ms | 49.1 ms | 30.8 ms | 49.5 ms | 57.9 ms | 43.6 ms |
| QNX, no `SCHED_FIFO` | 300 / 300 | 154.9 ms | 236.0 ms | 11,453.8 ms | 29,738.0 ms | 30,085.4 ms | 122.6 ms |
| Linux VM, `SCHED_FIFO` 20 | 17 / 300 | 19.2 ms | 29.8 ms | 19.7 ms | 73.9 ms | 80.9 ms | 26.1 ms |
| Linux VM, no `SCHED_FIFO` | 299 / 300 | 21.2 ms | 979.4 ms | 17,560.3 ms | 76,295.7 ms | 78,044.9 ms | 975.8 ms |

`SCHED_FIFO` helps both guests: QNX drops from 300 to 3 missed frames, Linux
from 299 to 17. QNX is stronger under the same hog load, but Linux also keeps
the median work low; its failures are scheduling stalls, visible as the 979 ms
p99 work and 74–81 s lateness tail without FIFO. Both pairs use `mlockall`.
The QNX pair is checked with `pidin` and retained under
`bench/runs/qnx-stress/`.

## Fault injection

300-frame native 20 Hz, QNX, `SCHED_FIFO` 10, mlockall.

| Fault | Frames | Dropped | Missed | p50 work | p99 work | p99 late | max late |
|---|---:|---:|---:|---:|---:|---:|---:|
| Drop every 50th | 295 | 5 | 1 | 28.8 ms | 42.9 ms | 43.5 ms | 50.3 ms |
| Blank every 50th | 300 | 0 | 0 | 24.0 ms | 41.4 ms | 42.2 ms | 49.9 ms |
| Delay every 50th by 100 ms | 300 | 0 | 23 | 30.5 ms | 110.1 ms | 128.1 ms | 143.0 ms |

The estimator recovered from dropped and blank frames. Injected delays appear
in lateness and missed deadlines.

## QNX message passing

`apps/qnx-msg` measures a **same-process**, 64-byte `MsgSend` / `MsgReceive` /
`MsgReply` round trip. It is an IPC microbenchmark, not the full sensor→SLAM
handoff.

| Run | Iterations | p50 | p95 | p99 | max |
|---|---:|---:|---:|---:|---:|
| 1 | 10,000 | 3.97 µs | 5.33 µs | 7.68 µs | 676.99 µs |
| 2 | 10,000 | 4.01 µs | 5.11 µs | 8.02 µs | 28.44 µs |

The median round trip is about 4 µs. One run had a 677 µs outlier.

## Memory

- Linux full sequence: peak RSS 99.7 MB (native) and 100.3 MB (fixed 25 Hz).
- Linux QEMU full sequence: peak RSS 70.0 MB (all four runs).
- Linux 300-frame window: 23.5 MB.
- QNX `getrusage(ru_maxrss)` returns 0, so the runner reports `n/a`.
  A `pidin -p qnx-slam memory` snapshot during a 1000-frame run showed:
  code 10 MB, data 5.4 MB, stack 512 KB–2 MB per thread, 6 threads, and about
  2 MB of heap segments. This is a process-size snapshot, not RSS.

## Accuracy

All full-sequence, monocular, no loop closure.

| Platform | Mode | ATE SE(3) | ATE Sim(3) | Tracked | Jumps | RPE1 trans / yaw | RPE10 trans / yaw |
|---|---|---|---:|---:|---:|---:|---:|
| Linux | native 20 Hz | 1.282 m | 0.867 m | 95.57 % | 0 | 0.414 m / 1.56° | 2.378 m / 4.46° |
| Linux QEMU | native + fixed 25/30 | 1.282 m | 0.867 m | 95.57 % | 0 | 0.414 m / 1.56° | 2.378 m / 4.46° |
| QNX | native 20 Hz (run 1) | 1.498 m | 1.427 m | 93.75 % | 1 | 0.423 m / 7.30° | 2.497 m / 35.05° |
| QNX | native 20 Hz (cold repeat) | 1.498 m | 1.427 m | 93.75 % | 1 | 0.423 m / 7.30° | 2.497 m / 35.05° |
| QNX | native 20 Hz (warm repeat) | 1.525 m | 1.510 m | 94.64 % | 0 | 0.435 m / 6.22° | 2.492 m / 27.48° |
| Linux | fixed 25 Hz | 1.467 m | 1.312 m | 95.57 % | 0 | 0.432 m / 2.97° | 2.495 m / 18.42° |
| Linux | fixed 30 Hz | 1.262 m | 0.908 m | 95.57 % | 0 | 0.413 m / 1.55° | 2.364 m / 4.64° |
| QNX | fixed 25 Hz | 1.414 m | 0.984 m | 94.99 % | 1 | 0.418 m / 1.92° | 2.377 m / 5.77° |
| QNX | fixed 30 Hz | 1.374 m | 0.928 m | 95.50 % | 0 | 0.418 m / 1.37° | 2.399 m / 4.50° |

All four full-sequence Linux QEMU runs produced the same trajectory hash, so
their accuracy row is collapsed. QNX runs 1 and 2 also match exactly, but the
warm repeat differs: ATE 1.525 m, no jump, RPE10 yaw 27.5°. QNX yaw RPE remains
6–7° at 1 s and 27–35° at 10 s, well above Linux’s 1.56°/4.46°. QNX fixed-30 is
closer to Linux (1.37°/4.50°), so the native/25 Hz drift is schedule- and
run-dependent, not a different estimator. The bare-metal fixed rows are from
an earlier pass and differ, so do not read their ATE differences as a rate
effect.

## Reproduce

```bash
# Native 20 Hz, Linux, full sequence
./target/release/qnx-slam --data data/euroc/V1_01_easy \
  --max-frames 0 --pace timestamps --scale 0.5 --keypoints 400 --mlockall \
  --trajectory-out /tmp/traj-linux.txt --latency-out /tmp/latency-linux.csv

# Native 20 Hz, QNX, full sequence
QNX_HOST_IP=127.0.0.1 QNX_PORT=2222 scripts/qnx-run.sh \
  target/x86_64-pc-qnx/release/qnx-slam \
  --data /data/euroc/V1_01_easy \
  --max-frames 0 --pace timestamps --scale 0.5 --keypoints 400 \
  --sched-fifo --priority 10 --mlockall \
  --trajectory-out /data/traj-qnx.txt --latency-out /data/latency-qnx.csv

# QNX CPU hog, FIFO vs no FIFO; artifacts land in bench/runs/qnx-stress/
FIFO=1 PRIORITY=20 scripts/qnx-stress.sh
FIFO=0 scripts/qnx-stress.sh

# QNX message passing
scripts/qnx-msg.sh

# Linux parity VM (same QEMU shape, 4 vCPU/2 GB)
# see bench/runs/linux-vm/README.md
```

Score a trajectory:

```bash
.venv/bin/python bench/evaluate.py data/euroc/V1_01_easy /tmp/traj-linux.txt --rpe 1,10
```

## Caveats

- The primary comparison is two identical QEMU guests (4 vCPU, 2 GB, same host
  CPU set, `SCHED_FIFO` 10, `mlockall`). The QNX disk is IDE; the Linux guest
  uses virtio, so disk I/O is not identical. QNX’s cold-cache native run misses
  128 frames; warm runs miss 12–17. Report the warm-cache steady state only
  with that cold-start caveat. Bare-metal Linux is a reference, not the OS
  comparison.
- Telemetry is synchronous. A broken pipe disables it, but a slow reader can
  backpressure the runner; the telemetry-on row used the fast local bridge.
- No Windows row, real camera/IMU, Raspberry Pi, thermal/power measurement,
  resource manager, priority-inheritance test, or hypervisor demo yet.
- Full-sequence ATE is monocular without loop closure; the upstream
  stereo+IMU numbers are not directly comparable.
