# Results

All numbers come from this repository's runner. The machine-readable table is
[`../bench/results.csv`](../bench/results.csv); the message-passing numbers are
in [`../bench/qnx-msg.csv`](../bench/qnx-msg.csv).

![Rerun telemetry from the QNX run](img/rerun-demo.jpg)

Rerun 0.29.2 on the Linux host, fed by the QNX runner over SSH: map points,
camera trajectory, the current EuRoC frame with ORB keypoints, and end-to-end
timing.

## Methodology

EuRoC cam0 is a **20 Hz** stream: the `data.csv` timestamps are 50 ms apart
(2911 of 2911 deltas round to 50 ms in `V1_01_easy`).

- **Native mode:** `--pace timestamps` sleeps until each frame's source time.
  The budget is the source period, 50 ms.
- **Stress mode:** `--pace fixed --rate 25/30` feeds frames faster than the
  sensor (1.25× / 1.5×). The budget is 40 / 33.3 ms.
- **`missed`** counts frames whose pose output arrives more than one period
  after the scheduled arrival. It is end-to-end: decode + track + write.
- **`proc_misses`** counts frames whose estimator time alone exceeds the
  period. This is the old, narrower metric.
- **`lateness`** is output time minus scheduled arrival; the CSV keeps it per
  frame.
- Accuracy is ATE after SE(3) alignment, plus Sim(3) and tracked percentage.
  Monocular `OrbSlam`, no loop closure, `--scale 0.5 --keypoints 400`.

The QNX target is QNX SDP 8.0.0 (image build 2026-10-30) in QEMU 7.2.22, KVM,
4 vCPU, 2 GB RAM, vCPUs pinned to host CPUs 4–11. The runner uses
`SCHED_FIFO` priority 10, `mlockall`, and runs as root. Linux is bare metal.

## Native 20 Hz, full sequence

EuRoC `V1_01_easy`, all 2912 frames.

| Platform | Missed | p50 total | p95 total | p99 total | max total | p50 proc | p99 proc | ATE SE(3) | ATE Sim(3) | Tracked | Jumps |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Linux | 2 / 2912 | 25.0 ms | 33.3 ms | 37.2 ms | 54.8 ms | 20.6 ms | 32.3 ms | 1.282 m | 0.867 m | 95.57 % | 0 |
| QNX | 12 / 2912 | 30.5 ms | 41.9 ms | 46.5 ms | 116.5 ms | 24.2 ms | 40.7 ms | 1.498 m | 1.427 m | 93.75 % | 1 |

This is the headline QNX result: at the sensor's native 20 Hz, QNX meets the
50 ms budget on 99.6 % of frames. The estimator alone (`proc_misses` = 1)
meets it on all but one.

## Fixed-rate stress, full sequence

No late-frame dropping. Once a frame falls behind, the fixed schedule keeps
accumulating lateness, so `missed` grows quickly. `proc_misses` isolates the
estimator cost.

| Platform | Rate | Missed | Proc misses | p50 total | p99 total | max total | ATE SE(3) | ATE Sim(3) | Tracked |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Linux | 25 Hz | 221 / 2912 | 50 | 24.2 ms | 48.9 ms | 70.9 ms | 1.467 m | 1.312 m | 95.57 % |
| Linux | 30 Hz | 41 / 2912 | 6 | 22.6 ms | 34.0 ms | 74.4 ms | 1.262 m | 0.908 m | 95.57 % |
| QNX | 25 Hz | 290 / 2912 | 33 | 31.0 ms | 45.4 ms | 54.9 ms | 1.414 m | 0.984 m | 94.99 % |
| QNX | 30 Hz | 2401 / 2912 | 946 | 34.2 ms | 82.1 ms | 131.3 ms | 1.374 m | 0.928 m | 95.50 % |

The 30 Hz QNX run is a genuine stress failure: the median total is 34.2 ms
against a 33.3 ms budget, so almost every frame is late. That is useful
evidence, not a headline.

ATE is not monotonic across rates. The estimator is stochastic (RANSAC) and
local mapping is asynchronous, so a different schedule can pick a different
keyframe and a different map. Earlier 300-frame runs happened to be identical
across 20/25/30 Hz; full runs diverge.

## QNX real-time experiments

300-frame native 20 Hz runs, QNX only unless stated.

| Experiment | Missed | p50 total | p99 total | max total | p99 proc | Note |
|---|---:|---:|---:|---:|---:|---|
| Baseline + mlockall | 2 / 300 | 31.3 ms | 46.3 ms | 80.7 ms | 38.2 ms | `SCHED_FIFO` 10 |
| No mlockall | 0 / 300 | 30.1 ms | 45.9 ms | 46.9 ms | 38.8 ms | no page-pressure case |
| Telemetry on | 0 / 300 | 30.2 ms | 42.6 ms | 47.0 ms | 37.7 ms | keypoints + map points |
| 4 CPU hogs, `SCHED_FIFO` 20 | 0 / 300 | 30.6 ms | 46.6 ms | 49.3 ms | 41.4 ms | hog at default priority 10 |
| 4 CPU hogs, no `SCHED_FIFO` | 300 / 300 | 151.2 ms | 261.3 ms | 297.4 ms | 150.3 ms | time-sliced with the hog |

The stress pair is the clearest QNX result: four busy-spin threads at the
default priority push the non-real-time run to 151 ms p50; raising the tracker
to `SCHED_FIFO` 20 restores 30.6 ms p50 and zero missed deadlines.

## Fault injection

300-frame native 20 Hz, QNX, `SCHED_FIFO` 10, mlockall.

| Fault | Frames | Dropped | Missed | p50 total | p99 total | max total |
|---|---:|---:|---:|---:|---:|---:|
| Drop every 50th frame | 295 | 5 | 1 | 28.8 ms | 42.9 ms | 49.7 ms |
| Blank every 50th frame | 300 | 0 | 0 | 24.0 ms | 41.4 ms | 49.1 ms |
| Delay every 50th by 100 ms | 300 | 0 | 23 | 30.5 ms | 110.1 ms | 142.3 ms |

The estimator recovers from a dropped frame and from a black frame without
losing the run. Injected delays show up directly in `lateness` and `missed`.

## QNX message passing

`apps/qnx-msg` measures a 64-byte `MsgSend` / `MsgReceive` / `MsgReply`
round trip on the QNX VM.

| Run | p50 | p95 | p99 | max |
|---|---:|---:|---:|---:|
| 10,000 iterations | 3.97 µs | 5.33 µs | 7.68 µs | 676.99 µs |
| 10,000 iterations | 4.01 µs | 5.11 µs | 8.02 µs | 28.44 µs |

The median IPC round trip is about 4 µs. One run had a 677 µs outlier; the
other stayed under 29 µs. That is the path a separate sensor replay process
would use to hand frames to the SLAM process.

## Memory

- Linux full sequence: peak RSS 99.7 MB (native) and 100.3 MB (fixed 25 Hz).
- Linux 300-frame window: 23.5 MB.
- QNX `getrusage(ru_maxrss)` is not populated, so the runner reports `n/a`.
  A `pidin -p qnx-slam memory` snapshot during a 1000-frame run showed:
  code 10 MB, data 5.4 MB, stack 512 KB–2 MB per thread, 6 threads, and about
  2 MB of heap segments. This is a process-size snapshot, not RSS.

## Accuracy matrix

All full-sequence, monocular, no loop closure.

| Platform | Mode | ATE SE(3) | ATE Sim(3) | Tracked | Jumps |
|---|---|---|---:|---:|---:|
| Linux | native 20 Hz | 1.282 m | 0.867 m | 95.57 % | 0 |
| Linux | fixed 25 Hz | 1.467 m | 1.312 m | 95.57 % | 0 |
| Linux | fixed 30 Hz | 1.262 m | 0.908 m | 95.57 % | 0 |
| QNX | native 20 Hz | 1.498 m | 1.427 m | 93.75 % | 1 |
| QNX | fixed 25 Hz | 1.414 m | 0.984 m | 94.99 % | 1 |
| QNX | fixed 30 Hz | 1.374 m | 0.928 m | 95.50 % | 0 |

The QNX numbers are close to Linux but not identical. That is expected from a
different scheduler and asynchronous mapping, not a correctness failure.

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

# QNX CPU hog, FIFO vs no FIFO
FIFO=1 PRIORITY=20 scripts/qnx-stress.sh
FIFO=0 scripts/qnx-stress.sh

# QNX message passing
./qnx-msg 10000
```

Score a trajectory:

```bash
.venv/bin/python bench/evaluate.py data/euroc/V1_01_easy /tmp/traj-linux.txt --rpe 1,10
```

## Caveats

- QNX runs in QEMU; Linux runs bare metal. Do not compare raw wall time as a
  QNX speed win. The claim is bounded lateness under load.
- No Windows row yet.
- No real camera/IMU, no Raspberry Pi, no thermal/power measurement.
- No resource manager, priority-inheritance test, or hypervisor demo yet.
- Full-sequence ATE is monocular without loop closure; the upstream
  stereo+IMU numbers are not directly comparable.
