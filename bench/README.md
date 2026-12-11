# Benchmarks

This directory holds the benchmark protocol and the result tables. The plan is
in [`../PORTINGPLAN.md`](../PORTINGPLAN.md); current numbers are in
[`results.csv`](results.csv) and [`../docs/results.md`](../docs/results.md).

Current QNX config: QNX 8.0.0, QEMU 7.2.22 with KVM, 4 vCPU, 2 GB, vCPUs
pinned to host CPUs 4–11, `SCHED_FIFO` priority 10.

## Questions

1. **Port correctness.** Does QNX produce the same trajectory as Linux and
   Windows on the same EuRoC window?
2. **Deadline behaviour.** At 30 Hz, how many frames miss the 33.3 ms budget,
   and what are p50/p95/p99/max, with and without a CPU hog?
3. **Pipeline comparison.** How do monocular `OrbSlam`, stereo `OrbSlam`,
   stereo+IMU `Vio`, and loop-closing `OrbSlam` compare on the same sequence?
4. **External context.** How do the numbers sit against Basalt (upstream
   `STATUS.md`) and ORB-SLAM3 (paper)? Literature only, clearly labelled.

## Matrix

| Platform | Build | Binary | Sequences |
|---|---|---|---|
| QNX 8.0 QEMU x86_64 | `scripts/qnx-build.sh` | `qnx-slam` | MH_01, V1_01 |
| Linux bare metal | `cargo build --release` | `qnx-slam`, upstream app | MH_01, MH_03, V1_01, V2_03 |
| Windows 11 bare metal | `cargo build --release` | `qnx-slam`, upstream app | same |

## Metrics

- ATE SE(3) RMSE (metres), RPE 1 s and 10 s.
- Run wall time.
- Per-frame process time: p50, p95, p99, max.
- Deadline misses at 30 Hz.
- CPU time per image where available.

Three measured runs after one warm-up; report the median. Keep one
machine-readable `results.csv`.

## Protocol

- Same commit SHA, config, dataset, and frame window on every platform.
- Record `uname -a`, CPU model, RAM, QEMU version, Rust version, and QNX SDP
  version next to the results.
- QNX: 4 vCPU, 4 GB, KVM, QEMU pinned with `taskset`.
- Stress run: one CPU hog per core other than the SLAM core.
- Score with `evo` or upstream `scripts/eval/evaluate.py`.
- Store runs under `bench/<platform>/<pipeline>/<sequence>/run-<n>/`.

## Fairness

QNX runs in QEMU. Linux and Windows can run bare metal. Do not present raw
wall time as a QNX speed claim. The defensible claims are:

- accuracy parity across platforms;
- bounded lateness and fewer deadline misses under load;
- every timing number labelled with its platform and virtualization.
