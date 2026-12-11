# Benchmarks

This directory holds the benchmark protocol and result tables. The plan is in
[`../PORTINGPLAN.md`](../PORTINGPLAN.md); current numbers are in
[`results.csv`](results.csv), [`qnx-msg.csv`](qnx-msg.csv), and
[`../docs/results.md`](../docs/results.md).

Current QNX config: QNX 8.0.0, QEMU 7.2.22 with KVM, 4 vCPU, 2 GB, vCPUs pinned
to host CPUs 4–11, `SCHED_FIFO` priority 10, `mlockall`, root.

Parity Linux guest: Ubuntu 24.04.5, same QEMU container, 4 vCPU, 2 GB, same
cpuset, `SCHED_FIFO` 10, `mlockall`. See
[`runs/linux-vm/README.md`](runs/linux-vm/README.md).

## Questions

1. **Native deadline.** EuRoC cam0 is 20 Hz. At the source timestamp cadence,
   how many frames miss the 50 ms end-to-end deadline?
2. **Stress.** At fixed 25/30 Hz, how does the system behave with and without
   `SCHED_FIFO` under CPU load?
3. **Robustness.** What happens after a dropped, blank, or delayed frame?
4. **Accuracy.** ATE SE(3)/Sim(3), tracked percentage, and RPE across Linux
   and QNX.
5. **QNX-specific.** Message-passing latency, memory locking, process memory.
6. **External context.** Basalt from upstream `STATUS.md`, ORB-SLAM3 paper.
   Literature only, clearly labelled.

## Matrix

| Platform | Build | Binary | Sequences |
|---|---|---|---|
| QNX 8.0 QEMU x86_64 | `scripts/qnx-build.sh` | `qnx-slam`, `qnx-hog`, `qnx-msg` | V1_01 |
| Linux QEMU x86_64 | `cargo build --release` | `qnx-slam` | V1_01 |
| Linux bare metal | `cargo build --release` | `qnx-slam` | V1_01 |
| Windows 11 bare metal | `cargo build --release` | `qnx-slam` | pending |

## Metrics

- `work_ms`: decode + track + write, after the scheduled point.
- `lateness_ms`: output minus scheduled arrival; includes backlog.
- `missed`: lateness more than one source period, or a failed frame.
- `proc_misses`: estimator time alone more than one period.
- `p50/p95/p99/max work` and `late`; `p50/p99 proc`.
- ATE SE(3) RMSE, Sim(3), tracked %, RPE 1 s / 10 s.
- Fault counts: dropped, blank, delayed.
- `sched_fifo`, `priority`, `mlockall` flags (`priority` 0 = no FIFO).
- `qnx-msg`: same-process 64-byte round-trip p50/p95/p99.
- Linux RSS; QNX `pidin` code/data/stack.

Three runs after one warm-up when time allows; report medians. The current full
sequence table is one run per cell.

## Protocol

- Native: `--pace timestamps`, 50 ms budget.
- Stress: `--pace fixed --rate 25/30`, no late-frame dropping; label the
  accumulated-lateness effect.
- Same commit SHA, config, dataset, and frame window on every platform.
- Record `uname -a`, CPU model, RAM, QEMU version, Rust version, and QNX SDP
  version with the results.
- QNX: 4 vCPU, 2 GB, KVM, QEMU pinned with `taskset`/Docker cpuset.
- Linux parity VM: same QEMU container, 4 vCPU, 2 GB, same cpuset,
  `SCHED_FIFO` 10, `mlockall`; see `runs/linux-vm/README.md`.
- Stress: `scripts/qnx-stress.sh` with 4 hog threads, `FIFO=1/0`.
- Fault injection: `--drop-every`, `--blank-every`, `--delay-every`.
- Score with `evo` or `bench/evaluate.py`.
- Retain raw runs under `bench/runs/`; see its README. The current native,
  Linux-VM, stress-pair, and fault artifacts are committed.

## Fairness

The primary comparison is QNX and Linux in identical QEMU guests. Do not
present raw wall time as a QNX speed claim. The defensible claims are:

- the same runner, inputs, vCPU count, RAM, host CPU set, scheduler, and
  `mlockall` on both guests;
- bounded lateness and deadline misses under load;
- every timing number labelled with its platform and virtualization.

Residual differences: QNX uses an IDE disk while Linux uses virtio, and the
guest kernels differ. Bare-metal Linux is a hardware reference, not the
OS comparison. Accuracy is reported as measured; QNX yaw drift is higher in
the native and 25 Hz runs.
