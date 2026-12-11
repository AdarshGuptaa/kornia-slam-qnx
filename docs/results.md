# Results

All numbers are from this repository's runner. Commands are at the bottom of
each section. The machine-readable table is [`../bench/results.csv`](../bench/results.csv).

## Host bring-up — 2026-12-11

Machine: Pop!_OS 24.04, 13th Gen Intel i5-13450HX, 16 threads, 15 GB RAM.
Binary: `cargo build --release -p qnx-slam`.
Sequence: EuRoC `V1_01_easy`, frames 0–299.

| Config | Pacing | p50 | p95 | p99 | max | misses / 300 | ATE SE(3) | ATE Sim(3) |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| native 752×480, 1000 kp | unpaced | 39.2 ms | 56.1 ms | 59.8 ms | 69.2 ms | 0 | 0.148 m | 0.028 m |
| native 752×480, 1000 kp | 30 Hz | 39.2 ms | 55.1 ms | 59.4 ms | 66.7 ms | 172 | — | — |
| 0.50 scale (376×240), 1000 kp | 30 Hz | 26.9 ms | 54.7 ms | 59.2 ms | 64.7 ms | 127 | — | — |
| 0.50 scale (376×240), 500 kp | 30 Hz | 20.8 ms | 29.5 ms | 34.4 ms | 36.9 ms | 4 | 0.251 m | 0.055 m |

The native run on the host is about 39 ms per frame, so 30 Hz needs tuning.
Scaling to 376×240 and lowering the ORB budget to 500 holds the deadline with
four late frames in the 300-frame window.

```bash
./target/release/qnx-slam \
  --data data/euroc/V1_01_easy \
  --max-frames 300 --rate 30 --scale 0.5 --keypoints 500 \
  --trajectory-out /tmp/traj.txt --latency-out /tmp/latency.csv
.venv/bin/python bench/evaluate.py data/euroc/V1_01_easy /tmp/traj.txt
```

## QNX 8.0 — QEMU x86_64

Target: QNX SDP 8.0.0 (image build 2026-10-30), QEMU 7.2.22 from a Debian
bookworm container, KVM, 4 vCPU, 2 GB RAM, vCPUs pinned to host CPUs 4–11.
The runner requests `SCHED_FIFO` priority 10 and runs as root.
Sequence: the same `V1_01_easy` frames, 300 processed, `--scale 0.5
--keypoints 400`.

| Pacing | p50 | p95 | p99 | max | misses / 300 | ATE SE(3) | ATE Sim(3) |
|---|---:|---:|---:|---:|---:|---:|---:|
| 30 Hz (33.3 ms) | 24.7 ms | 34.5 ms | 38.6 ms | 41.0 ms | 23 | 0.227 m | 0.045 m |
| 25 Hz (40.0 ms) | 24.0 ms | 34.2 ms | 37.2 ms | 40.2 ms | 1 | 0.227 m | 0.045 m |
| 20 Hz (50.0 ms) | 25.0 ms | 37.3 ms | 41.3 ms | 45.3 ms | 0 | 0.227 m | 0.045 m |

The trajectory is identical at 25 Hz and 20 Hz (190 poses), so changing the
replay rate changes the scheduling result, not the estimator result. At 30 Hz,
the remaining late frames are keyframe/local-mapping bursts; the median frame
is still under the deadline.

Reproduce (the VM must be running; see the README):

```bash
QNX_HOST_IP=127.0.0.1 QNX_PORT=2222 scripts/qnx-run.sh \
  target/x86_64-pc-qnx/release/qnx-slam \
  --data /data/euroc/V1_01_easy-demo \
  --max-frames 300 --rate 25 --scale 0.5 --keypoints 400 --sched-fifo \
  --trajectory-out /data/traj-qnx.txt --latency-out /data/latency-qnx.csv
```

The demo dataset is a 400-frame cam0 subset (140 MB) copied to `/data/euroc`.
Scoring runs on the host against the full sequence's ground truth, because the
subset carries only the cam0 frames the runner needs.
