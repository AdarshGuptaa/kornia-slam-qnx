# Results

All numbers are from this repository's runner and are reproducible with the
commands below. QNX rows are added after the QEMU target is booted.

## Host bring-up — 2026-12-11

Machine: Pop!_OS 24.04, 13th Gen Intel i5-13450HX, 16 threads, 15 GB RAM.
Binary: `cargo build --release -p qnx-slam`.
Sequence: EuRoC `V1_01_easy`, frames 0–299, 30 Hz pacing.

| Config | p50 | p95 | p99 | max | misses / 300 | ATE SE(3) | ATE Sim(3) |
|---|---:|---:|---:|---:|---:|---:|---:|
| native 752×480, 1000 kp | 39.2 ms | 55.1 ms | 59.4 ms | 66.7 ms | 172 | — | — |
| 0.50 scale (376×240), 1000 kp | 26.9 ms | 54.7 ms | 59.2 ms | 64.7 ms | 127 | 0.148 m | 0.028 m |
| 0.50 scale (376×240), 500 kp | 20.8 ms | 29.5 ms | 34.4 ms | 36.9 ms | 4 | 0.251 m | 0.055 m |

The 500-keypoint row is the current demo profile: it holds 30 Hz on the host
with four late frames in the first 300-frame window. ATE here covers only the
startup window, not the full sequence; it is a sanity check, not the benchmark
result.

```bash
./target/release/qnx-slam \
  --data data/euroc/V1_01_easy \
  --max-frames 300 --rate 30 --scale 0.5 --keypoints 500 \
  --trajectory-out /tmp/traj.txt --latency-out /tmp/latency.csv
.venv/bin/python bench/evaluate.py data/euroc/V1_01_easy /tmp/traj.txt
```

## QNX 8.0 — QEMU x86_64

Pending: the host QEMU/libvirt packages are not installed yet. The QNX binary
has been cross-compiled and verified as a QNX ELF; runtime numbers go here once
the VM boots.
