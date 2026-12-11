# kornia-slam-qnx

Real-time monocular SLAM in Rust, ported to **QNX 8.0** and demonstrated on a
QEMU x86_64 target.

[Upstream: kornia-slam](https://github.com/kornia/kornia-slam) · Apache-2.0 ·
QNX Global Hackathon 2026

> **Status: QNX demo and full-sequence benchmark run.** The monocular runner
> builds for `x86_64-pc-qnx` and runs in a QNX 8.0 QEMU target under
> `SCHED_FIFO`. On the full 2912-frame EuRoC `V1_01_easy` sequence it misses 22
> frames at 25 Hz (ATE 1.543 m). Live Rerun telemetry is available on the host.
> The 300-frame window is identical across replay rates; full runs diverge
> through RANSAC and asynchronous local mapping, as expected.

## Demo

![Rerun telemetry from the QNX run](docs/img/rerun-demo.jpg)

Live Rerun view of the QNX run: map points, camera trajectory, the current
EuRoC frame with ORB keypoints, and per-frame latency. The QNX target is
headless; Rerun runs on the Linux host and receives telemetry over SSH.

## Why QNX

SLAM has a per-frame deadline. A late pose is a navigation failure, not a slow
frame. QNX provides strict priority scheduling, bounded interrupt latency, and
native message passing. This port runs the same kornia-slam estimator on QNX,
Linux, and Windows so the accuracy can be compared like for like, then measures
whether the QNX run holds a 30 Hz deadline under load.

The demo replays a public EuRoC sequence instead of using a live camera. That
is deliberate: the sensor data is reproducible, and the interesting claim is
about the operating system, not the dataset.

## What runs

- `kornia-slam`'s `SlamSystem` with the monocular `OrbSlam` pipeline.
- A small EuRoC cam0 reader and TUM trajectory writer in `apps/qnx-slam`.
- Optional `SCHED_FIFO` (`--sched-fifo`) with per-frame latency logging.
- A QNX build that does not use GStreamer, turbojpeg, Rerun, or a camera stack.

The upstream `kornia-slam-app` is **not** part of the QNX build. Its Rerun/TUI
and live-camera dependencies are host-only and would add porting surface without
helping the demo.

## Target and toolchain

| Item | Value |
|---|---|
| QNX version | QNX SDP 8.0.x (exact build recorded in `PORTING.md`) |
| Target | QEMU x86_64 (`qemu-system-x86_64`), image built with `mkqnximage` |
| Rust | `nightly-2026-11-09`, `x86_64-pc-qnx` |
| Standard library | `-Zbuild-std=std,panic_abort` from `rust-src` |
| QNX compiler | `qcc` 12.2.0, `gcc_ntox86_64` |
| Upstream pin | `kornia-slam` `a2b672d568f50019fffb2ae3603a1dbb9f29fb2b` |

QNX's packaged Rust compiler is older than kornia-slam's MSRV (1.89 for the
libraries, 1.91 for the app), so the port uses upstream nightly and builds the
target standard library. Upstream names the QNX 8 target `x86_64-pc-qnx` and
sets `target_os = "qnx"`; the old `x86_64-pc-nto-qnx800` name belongs to QNX's
1.85 toolchain. We considered downgrading kornia-slam to fit that toolchain;
it was rejected because no released kornia-slam version fits and the current
API is what the runner uses. See `DECISIONS.md` D-033.

## Current results (2026-12-11)

| Check | Result |
|---|---|
| Host build, Linux | pass |
| Host run, V1_01_easy, 300 frames, native 752×480, 30 Hz | 172/300 late, p50 39.2 ms |
| Host run, same window, 0.5 scale + 500 keypoints, 30 Hz | 4/300 late, p50 20.8 ms, p95 29.5 ms |
| QNX cross-build, `x86_64-pc-qnx` | pass, 12 MB QNX ELF |
| QNX 8.0 QEMU, 0.5 scale + 400 kp, 30 Hz | 23/300 late, p50 24.7 ms, p95 34.5 ms |
| QNX 8.0 QEMU, 0.5 scale + 400 kp, 25 Hz | 1/300 late, p50 24.0 ms, p95 34.2 ms, ATE 0.227 m |
| QNX 8.0 QEMU, 0.5 scale + 400 kp, 20 Hz | 0/300 late, p50 25.0 ms, p95 37.3 ms |

### Full-sequence benchmark

EuRoC `V1_01_easy`, all 2912 frames, monocular `OrbSlam`, no loop closure.

| Platform | Rate | Late / 2912 | p50 | p95 | ATE SE(3) | Tracked |
|---|---:|---:|---:|---:|---:|---:|
| Linux bare metal | 25 Hz | 0 | 19.8 ms | 26.8 ms | 1.282 m | 95.57 % |
| QNX 8.0 QEMU | 25 Hz | 22 | 23.9 ms | 34.6 ms | 1.543 m | 92.79 % |
| QNX 8.0 QEMU | 30 Hz | 319 | 26.0 ms | 36.2 ms | 1.353 m | 95.54 % |

Full table, RPE, and the stochasticity caveat: [`docs/results.md`](docs/results.md).
The QNX 30 Hz run scores better than the 25 Hz run because the asynchronous
map and RANSAC made different choices; it is not a scheduling benefit.

## Architecture

```
EuRoC cam0 PNGs + sensor.yaml
        │
        ▼
apps/qnx-slam  ──  Image<u8, 1>  ──►  SlamSystem::process_image
        │                                      │
        │                                      ▼
        │                              TrackingResult
        │                          pose_world_to_cam
        ▼                                      │
latency.csv  ◄── per-frame Instant        traj.txt (TUM)
```

The QNX-specific path is the scheduler and the deploy layer, not a fork of the
estimator: `.cargo/config.toml`, `scripts/qnx-build.sh`, `scripts/qnx-run.sh`,
and `apps/qnx-slam/src/rt.rs`.

## Repository layout

```
apps/qnx-slam/      EuRoC replay harness, TUM output, SCHED_FIFO hook, telemetry
tools/              host-side Rerun bridge and its tests
scripts/            QNX build, VM image, deploy, dataset download, Rerun demo
bench/              benchmark protocol and result tables
docs/               architecture and results
PORTINGPLAN.md      workstreams, milestones, benchmark matrix
PORTING.md          every QNX change and why
DECISIONS.md        development decision log: context, alternatives, consequences
```

## Build on the host (Linux or Windows)

The runner builds as a normal Rust binary; QNX is a separate target.

```bash
cargo build --release -p qnx-slam
```

Run a short EuRoC window:

```bash
scripts/fetch-demo-data.sh V1_01_easy
cargo run --release -p qnx-slam -- \
  --data data/euroc/V1_01_easy \
  --max-frames 300 \
  --rate 30 \
  --scale 0.5 \
  --keypoints 500 \
  --trajectory-out traj-linux.txt \
  --latency-out latency-linux.csv
```

`--rate 0` processes frames as fast as possible. `--sched-fifo` requests
`SCHED_FIFO` (root or `CAP_SYS_NICE` on Linux). `--scale` rescales the image and
the intrinsics together; `--keypoints` sets the ORB budget. The host profile is
`--scale 0.5 --keypoints 500` at 30 Hz; the QNX demo profile is
`--scale 0.5 --keypoints 400` at 25 Hz (1 late frame in 300). Native 752×480
needs about 40 ms per frame.

## Build for QNX

Prerequisites: QNX SDP 8.0 installed at `~/qnx800`, and the nightly toolchain
from `rust-toolchain.toml`.

```bash
source ~/qnx800/qnxsdp-env.sh
scripts/qnx-build.sh
```

The binary lands in `target/x86_64-pc-qnx/release/qnx-slam`.

## Run in QEMU

Create the target image once:

```bash
source ~/qnx800/qnxsdp-env.sh
scripts/build-vm.sh
```

Boot it headless and deploy:

```bash
cd ~/qnxprojects/targets/qemu-qnx800-x86_64
mkqnximage --run=-h
grep 'Startup complete' output/qemu.out

cd -
scripts/qnx-run.sh target/x86_64-pc-qnx/release/qnx-slam \
  --data /data/euroc/V1_01_easy \
  --max-frames 300 \
  --rate 25 \
  --scale 0.5 \
  --keypoints 400 \
  --sched-fifo \
  --trajectory-out /data/traj-qnx.txt \
  --latency-out /data/latency-qnx.csv
```

If the host has no libvirt bridge, `scripts/qnx-vm-docker.sh` boots the same
image through a QEMU container with KVM and user-mode networking, and forwards
SSH to `localhost:2222`:

```bash
scripts/qnx-vm-docker.sh
QNX_HOST_IP=127.0.0.1 QNX_PORT=2222 scripts/qnx-run.sh \
  target/x86_64-pc-qnx/release/qnx-slam \
  --data /data/euroc/V1_01_easy --max-frames 300 --rate 25 \
  --scale 0.5 --keypoints 400 --sched-fifo
```

The container is built from `scripts/qemu-docker/Dockerfile`, gets `/dev/kvm`,
and is pinned to a CPU set (`QNX_VM_CPUSET`, default `4-11`). For a system QEMU,
`scripts/qnx-vm.sh` boots the image directly with QEMU user-mode networking.

Copy the dataset into the VM once with `scp` (the image script reserves a 4 GB
data partition and 20,000 data inodes), or use a shared path in your own QEMU
invocation:

```bash
mkdir -p /data/euroc
scp -P 2222 -r data/euroc/V1_01_easy root@127.0.0.1:/data/euroc/
```

For the full-sequence benchmark, use `--max-frames 0` and
`--data /data/euroc/V1_01_easy`. The default 3000 inodes are too few for the
2912 cam0 images plus the rest of the sequence; the image script now asks for
20,000.

## Live Rerun telemetry

QNX stays headless. The runner prints newline-delimited JSON on stdout; the
host bridge draws it in Rerun. The PNGs stay on the host, so only poses,
keypoints, map points, and timing cross the SSH link.

```bash
.venv/bin/pip install -r tools/requirements.txt
scripts/rerun-demo.sh
```

What appears in Rerun:

- `world/trajectory` — growing 3D camera path
- `world/camera` + `world/camera/pinhole` — current pose and intrinsics
- `image` + `image/keypoints` — the matching EuRoC frame and ORB points
- `world/map_points` — map points on keyframes
- `timing/process_ms` — per-frame latency
- `status` — `Tracked`, `KeyframeAccepted`, or `Skipped`

Useful controls:

```bash
DRY_RUN=1 scripts/rerun-demo.sh     # parse only, no viewer
MAX_FRAMES=100 scripts/rerun-demo.sh
NO_SPAWN=1 scripts/rerun-demo.sh    # log without opening a window
```

Files: `apps/qnx-slam/src/telemetry.rs`, `tools/rerun_bridge.py`,
`scripts/rerun-demo.sh`, and `scripts/test-telemetry.sh`.

## Benchmarks

The protocol is in [`bench/README.md`](bench/README.md) and
[`PORTINGPLAN.md`](PORTINGPLAN.md). The short version:

- **Accuracy:** ATE SE(3) RMSE and RPE 1 s / 10 s on EuRoC. The same sequence
  and frame window on QNX, Linux, and Windows should produce the same numbers;
  that is the correctness check for the port.
- **Timing:** per-frame p50/p95/p99, max, and 30 Hz deadline misses, with and
  without a CPU hog.
- **Pipelines:** monocular `OrbSlam`, stereo `OrbSlam`, stereo+IMU `Vio`, and
  loop-closing `OrbSlam`, where the host build supports them.
- **Fairness:** QNX runs in QEMU; Linux and Windows can run bare metal. Raw
  wall time is labelled by platform and is not presented as "QNX is faster".

Results are written to `bench/` and summarised in `docs/results.md`.

## Verify the QNX connection

Reviewers can check these files directly:

- `.cargo/config.toml` — QNX target, `qcc` linker, C toolchain environment.
- `rust-toolchain.toml` — pinned nightly plus `rust-src` for `build-std`.
- `scripts/qnx-build.sh` — the exact `x86_64-pc-qnx` build command.
- `scripts/build-vm.sh` — `mkqnximage` invocation for the QEMU target.
- `scripts/qnx-run.sh` — `scp` plus `ssh` deploy to the running QNX VM.
- `apps/qnx-slam/src/rt.rs` — `SCHED_FIFO` via `sched_setscheduler`.
- `apps/qnx-slam/src/main.rs` — EuRoC replay, `SlamSystem`, latency CSV.
- `PORTING.md` — every QNX-specific change, with dates and reasons.

The runtime evidence is the QEMU console (`Startup complete`, `uname -a`), the
`qnx-slam` binary running on QNX, and the generated `latency-qnx.csv` and
`traj-qnx.txt`.

## Hackathon

- **Category:** Open-Source Contribution & Ports.
- **Upstream:** https://github.com/kornia/kornia-slam
- **Upstream PR:** _to be added if a QNX change is accepted upstream._
- **Demo video:** _to be added (under 3 minutes)._

## License

Apache-2.0. `kornia-slam` and `kornia-rs` are Apache-2.0; see [`NOTICE`](NOTICE).
