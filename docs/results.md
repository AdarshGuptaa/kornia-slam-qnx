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
`SCHED_FIFO` priority 10, `mlockall`, and runs as root. Linux is bare metal
with `mlockall` but CFS scheduling. The QNX-vs-Linux headline therefore
compares OS + scheduler policy + virtualization, not the OS alone.

## Native 20 Hz, full sequence

EuRoC `V1_01_easy`, all 2912 frames, `--scale 0.5 --keypoints 400`.

| Platform | Missed | p50 work | p95 work | p99 work | max work | p50 late | p99 late | max late | p50 proc | p99 proc |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Linux | 2 / 2912 | 25.0 ms | 33.3 ms | 37.2 ms | 54.8 ms | 25.1 ms | 37.4 ms | 54.9 ms | 20.6 ms | 32.3 ms |
| QNX | 12 / 2912 | 30.5 ms | 41.9 ms | 46.5 ms | 116.5 ms | 31.1 ms | 47.4 ms | 117.1 ms | 24.2 ms | 40.7 ms |

At the native 20 Hz cadence, QNX meets the 50 ms end-to-end budget on 99.6 %
of frames. The estimator alone (`proc_misses` = 1) misses one.

## Fixed-rate stress, full sequence

No late-frame dropping. When work overruns the fixed schedule, lateness can
catch up for a while and then re-accumulate, so the `late` tail can be seconds
even when per-frame work is tens of milliseconds. `proc_misses` isolates
estimator cost.

| Platform | Rate | Missed | Proc misses | p50 work | p99 work | p50 late | p99 late | max late | ATE SE(3) | Tracked |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Linux | 25 Hz | 221 / 2912 | 50 | 24.2 ms | 48.9 ms | 24.4 ms | 351.9 ms | 378.7 ms | 1.467 m | 95.57 % |
| Linux | 30 Hz | 41 / 2912 | 6 | 22.6 ms | 34.0 ms | 22.7 ms | 34.2 ms | 74.5 ms | 1.262 m | 95.57 % |
| QNX | 25 Hz | 290 / 2912 | 33 | 31.0 ms | 45.4 ms | 31.4 ms | 59.5 ms | 70.8 ms | 1.414 m | 94.99 % |
| QNX | 30 Hz | 2401 / 2912 | 946 | 34.2 ms | 82.1 ms | 222.2 ms | 18,507.7 ms | 18,943.6 ms | 1.374 m | 95.50 % |
| QNX | 30 Hz, drop late | 124 / 296 | 20 | 28.5 ms | 42.6 ms | 30.6 ms | 68.5 ms | 74.9 ms | — | — |

The QNX 30 Hz no-drop run is a schedule-backlog failure: median work is
34.2 ms against a 33.3 ms budget, but median lateness is 222 ms and the tail is
~19 s. It is not a per-frame 34 ms result. With `--drop-late`, 4 frames were
dropped and the tail stays under 75 ms, but the fixed schedule still leaves
124 of 296 processed frames more than one period late.

## QNX real-time experiments

300-frame native 20 Hz runs.

| Experiment | Missed | p50 work | p99 work | p50 late | p99 late | max late | p99 proc |
|---|---:|---:|---:|---:|---:|---:|---:|
| Baseline + mlockall | 2 / 300 | 31.3 ms | 46.3 ms | 31.9 ms | 48.4 ms | 81.3 ms | 38.2 ms |
| No mlockall | 0 / 300 | 30.1 ms | 45.9 ms | 30.4 ms | 46.3 ms | 47.3 ms | 38.8 ms |
| Telemetry on | 0 / 300 | 30.2 ms | 42.6 ms | 30.6 ms | 43.1 ms | 47.4 ms | 37.7 ms |
| 4 CPU hogs, `SCHED_FIFO` 20 | 1 / 300 | 30.3 ms | 46.7 ms | 30.6 ms | 47.0 ms | 50.2 ms | 42.1 ms |
| 4 CPU hogs, no `SCHED_FIFO` | 300 / 300 | 151.0 ms | 288.4 ms | 11,523.4 ms | 30,474.6 ms | 30,802.6 ms | 169.6 ms |

The stress pair is verified with the hog running (`pidin` check) and retained
under `bench/runs/qnx-stress/`. `SCHED_FIFO` 20 keeps the native cadence with
one missed frame; the non-real-time run is 300/300 late with a 30 s tail.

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
| QNX | native 20 Hz | 1.498 m | 1.427 m | 93.75 % | 1 | 0.423 m / 7.30° | 2.497 m / 35.05° |
| Linux | fixed 25 Hz | 1.467 m | 1.312 m | 95.57 % | 0 | 0.432 m / 2.97° | 2.495 m / 18.42° |
| Linux | fixed 30 Hz | 1.262 m | 0.908 m | 95.57 % | 0 | 0.413 m / 1.55° | 2.364 m / 4.64° |
| QNX | fixed 25 Hz | 1.414 m | 0.984 m | 94.99 % | 1 | 0.418 m / 1.92° | 2.377 m / 5.77° |
| QNX | fixed 30 Hz | 1.374 m | 0.928 m | 95.50 % | 0 | 0.418 m / 1.37° | 2.399 m / 4.50° |

ATE is not monotonic across rates. The estimator is stochastic (RANSAC) and
local mapping is asynchronous, so different schedules choose different
keyframes. Full runs diverge; earlier 300-frame runs were identical across
rates.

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
```

Score a trajectory:

```bash
.venv/bin/python bench/evaluate.py data/euroc/V1_01_easy /tmp/traj-linux.txt --rpe 1,10
```

## Caveats

- QNX runs in QEMU; Linux runs bare metal. The QNX row also uses
  `SCHED_FIFO`; Linux uses CFS. Do not read this as an OS-only comparison.
- Telemetry is synchronous. A broken pipe disables it, but a slow reader can
  backpressure the runner; the telemetry-on row used the fast local bridge.
- No Windows row, real camera/IMU, Raspberry Pi, thermal/power measurement,
  resource manager, priority-inheritance test, or hypervisor demo yet.
- Full-sequence ATE is monocular without loop closure; the upstream
  stereo+IMU numbers are not directly comparable.
