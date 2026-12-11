# Porting log

Chronological record of the QNX port: what changed, why, and what is still
unverified. `PORTINGPLAN.md` is the forward-looking plan; this file is the
evidence trail. `DECISIONS.md` records the reasoning behind each major choice,
including the options that were rejected.

## 2026-12-11 — bootstrap

### Decisions

- **Upstream:** `kornia-slam` main at
  `a2b672d568f50019fffb2ae3603a1dbb9f29fb2b` (workspace 0.2.0). The latest
  release is `v0.1.0`; main is newer and the `SlamSystem` API we use is stable.
- **Rust:** `nightly-2026-11-09` with `rust-src`. `x86_64-pc-qnx` is tier 3,
  so the target std is built with `-Zbuild-std=std,panic_abort`.
- **Why not QNX's Rust package:** it ships rustc 1.85.1, below kornia-slam's
  MSRV (1.89 libraries, 1.91 app).
- **Target name:** `x86_64-pc-qnx`, `target_os = "qnx"`. The old
  `x86_64-pc-nto-qnx800` name belongs to QNX's 1.85 toolchain.
- **Scope:** the monocular `SlamSystem` library path only. The upstream app's
  Rerun/TUI/live-camera stack is host-only.

### Files added

- `apps/qnx-slam` — EuRoC cam0 replay, TUM writer, latency CSV, `SCHED_FIFO`
  hook in `src/rt.rs`.
- `.cargo/config.toml` — `qcc` linker and `CC`/`CXX`/`AR` for QNX.
- `scripts/qnx-build.sh` — explicit `--target x86_64-pc-qnx -Zbuild-std`.
- `scripts/build-vm.sh` — `mkqnximage --type=qemu --arch=x86_64`.
- `scripts/qnx-run.sh` — strip, `scp`, `ssh` to the VM.
- `scripts/fetch-demo-data.sh` — EuRoC MH/V sequences.

### Verified

- Host `cargo build --release -p qnx-slam`: passes.
- Host run, `V1_01_easy`, 300 frames, `--rate 0`: 0 errors, 191 trajectory
  rows, p50 39.2 ms, p95 56.1 ms, p99 59.8 ms, max 69.2 ms. This is unpaced
  host throughput, not a QNX or 30 Hz result.
- QNX build, `scripts/qnx-build.sh`: passes in 57 s after the two patches.
  `file` reports `ELF 64-bit LSB pie executable, x86-64`, interpreter
  `/usr/lib/ldqnx-64.so.2`; `ntox86_64-readelf` confirms ELF64 / x86-64.
- QNX runtime: runs in QEMU; see `2026-12-11 — first QNX run`.

### Known gaps

- The `qnx-slam` runner currently supports monocular EuRoC only.
- Stereo and IMU configs remain to be added.
- The Windows row and the external pipeline comparison are pending.
- `bench/` has the protocol; the scripts and result tables land after the first
  three-platform run.

## 2026-12-11 — first `x86_64-pc-qnx` build

### Symptom

`getrandom 0.3.4` aborts with:

```
error: target is not supported. You may need to define a custom backend
```

After adding QNX to its file backend, `atomic-wait 1.1.0` fails with:

```
error[E0433]: cannot find module or crate `platform` in this scope
```

and `getrandom` then needs `libc::__get_errno_ptr`, which its errno cfg did not
select for `target_os = "qnx"`.

### Change

- `patches/getrandom-0.3.4`:
  - add `target_os = "qnx"` to the `/dev/urandom` backend selection;
  - add the QNX target to the `libc` dependency table;
  - include `qnx` in the `__get_errno_ptr` branch.
- `patches/atomic-wait-1.1.0`: add `src/qnx.rs`, a short spin fallback, and
  select it for `target_os = "qnx"`.
- `Cargo.toml`: `[patch.crates-io]` entries for both crates.

### Why

`getrandom 0.4.4` already lists QNX in exactly the same `use_file` branch, so
the 0.3.4 fix is the same one-liner plus the dependency and errno plumbing.
`atomic-wait` has no QNX futex backend; it is used by `spindle` (faer's
worker pool) to park workers. The spin fallback is a demo shortcut and can
burn CPU while workers are idle; a production port should use a blocking
primitive.

### Verified

`scripts/qnx-build.sh` finishes with exit 0:

```
Finished `release` profile [optimized] target(s) in 57.48s
```

`file target/x86_64-pc-qnx/release/qnx-slam`:

```
ELF 64-bit LSB pie executable, x86-64, version 1 (SYSV), dynamically linked,
interpreter /usr/lib/ldqnx-64.so.2, 12 MB, not stripped
```

Host build with the patches still passes; the host uses the normal Linux
backend, not the QNX cfg. Runtime in QEMU is verified in the next entry.

### Upstream

Both are small enough for upstream PRs: `getrandom` (QNX 8 support in 0.3.x)
and `atomic-wait` (QNX backend).

## 2026-12-11 — VM image and demo profile

### Image

`scripts/build-vm.sh` builds the QNX 8.0 x86_64 QEMU image from the SDP:
`output/disk-qemu` 4.0 GB, `output/ifs.bin` 11 MB, `--data-size=4000`, SSH key
installed for root, hostname `qnx-slam`. No QSTI package is used.

### Demo profile

The native 752×480 monocular run is about 39 ms per frame on the host, which
misses a 30 Hz deadline. The runner now has `--scale` (image and intrinsics)
and `--keypoints` (ORB budget). Profile `--scale 0.5 --keypoints 500` on
`V1_01_easy`, frames 0–299, 30 Hz:

```
frames=300 errors=0 deadline_ms=33.3 misses=4
p50=20.8ms p95=29.5ms p99=34.4ms max=36.9ms
ate_se3_rmse=0.251 ate_sim3_rmse=0.055
```

The ATE covers the startup window only; it is a sanity check that the runner
and trajectory writer are correct, not a full-sequence benchmark.

### Runtime

QEMU is not installed system-wide on this host and `sudo` needs a password, so
the VM is booted through a QEMU container (`scripts/qnx-vm-docker.sh`) with KVM
and user-mode networking. The first run succeeded; numbers are in the next
entry.

## 2026-12-11 — first QNX run

### Environment

- QNX SDP 8.0.0 image, booted at `QNX qnx-slam 8.0.0 2026/10/30 ... x86pc x86_64`.
- QEMU 7.2.22 (Debian bookworm container), `-enable-kvm -cpu host`, 4 vCPU,
  2 GB RAM, vCPUs pinned to host CPUs 4–11.
- Binary: `target/x86_64-pc-qnx/release/qnx-slam`, stripped on deploy.
- Dataset: 400-frame cam0 subset of EuRoC `V1_01_easy` at
  `/data/euroc/V1_01_easy-demo`.

### Change

No new porting patch was needed for the run. `SCHED_FIFO` is requested through
`apps/qnx-slam/src/rt.rs` (`sched_setscheduler(0, SCHED_FIFO, ...)`) and succeeds
as root. The deploy path is `scripts/qnx-run.sh`; the VM is booted from the
`scripts/qemu-docker/Dockerfile` image without host root.

### Verified

300 frames, `--scale 0.5 --keypoints 400`, `SCHED_FIFO` priority 10:

| rate | p50 | p95 | p99 | max | misses / 300 |
|---|---:|---:|---:|---:|---:|
| 30 Hz | 24.7 ms | 34.5 ms | 38.6 ms | 41.0 ms | 23 |
| 25 Hz | 24.0 ms | 34.2 ms | 37.2 ms | 40.2 ms | 1 |
| 20 Hz | 25.0 ms | 37.3 ms | 41.3 ms | 45.3 ms | 0 |

The 25 Hz and 20 Hz trajectories are byte-identical (190 poses), so the
scheduling change does not alter the estimator result. ATE on the startup
window: 0.227 m SE(3), 0.045 m Sim(3), 0 jumps.

### Upstream

No PR yet. The two dependency patches (`getrandom 0.3.4`, `atomic-wait 1.1.0`)
are the upstream candidates.

## 2026-12-12 — live telemetry, full-sequence benchmark, VM inodes

### Telemetry

- Added `apps/qnx-slam/src/telemetry.rs`: newline-delimited JSON events for
  rig, frame pose/timing, keypoints, map points, and summary.
- Added `--telemetry`, `--telemetry-keypoints`, `--telemetry-map`.
- The human summary moves to stderr when telemetry is on, so stdout stays JSON.
- Added `tools/rerun_bridge.py`, `tools/test_rerun_bridge.py`,
  `scripts/rerun-demo.sh`, and `scripts/test-telemetry.sh`.
- The bridge runs Rerun on the host; QNX has no Rerun dependency and no display.
- A broken telemetry pipe disables telemetry; it does not stop SLAM.

Tests:

```
cargo test -p qnx-slam          # 5 passed
python -m unittest tools.test_rerun_bridge   # 4 passed
scripts/test-telemetry.sh       # cargo + python + 10-frame pipe
```

### Full-sequence benchmark

Full EuRoC `V1_01_easy`, 2912 frames, monocular `OrbSlam`, no loop closure,
`--scale 0.5 --keypoints 400`.

| Platform | Rate | Late | p50 | p95 | ATE SE(3) | Tracked |
|---|---:|---:|---:|---:|---:|---:|
| Linux | 25 Hz | 0 | 19.8 ms | 26.8 ms | 1.282 m | 95.57 % |
| Linux | 30 Hz | 8 | 18.0 ms | 25.3 ms | 1.535 m | 92.24 % |
| QNX | 25 Hz | 22 | 23.9 ms | 34.6 ms | 1.543 m | 92.79 % |
| QNX | 30 Hz | 319 | 26.0 ms | 36.2 ms | 1.353 m | 95.54 % |

The QNX 30 Hz run scores better than the 25 Hz run because the asynchronous
map and RANSAC made different choices; it is not a scheduling effect. Full
runs diverge after a few hundred frames.

### VM inode limit

The first full-sequence copy failed with `scp: dest open ... Failure`. The
default QNX data partition had 3000 inodes and the copy stopped at 2561 cam0
images. Rebuilt with:

```
mkqnximage ... --data-inodes=20000 --data-size=4000
```

`scripts/build-vm.sh` now passes `--data-inodes=20000` by default. The full
dataset then copied cleanly (2.0 GB, 2912 cam0 frames).

## Template for later entries

```
## YYYY-MM-DD — <change>

### Symptom
What failed, with the exact error.

### Change
File, function, and patch. Link to `patches/<crate>-<version>.patch` if any.

### Why
Why this is the correct QNX fix, not a workaround.

### Verified
Command run and output, including the QNX version and target.

### Upstream
PR/issue link, or "not sent".
```
