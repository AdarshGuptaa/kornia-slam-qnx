# Architecture

## Data path

1. `scripts/fetch-demo-data.sh` downloads a EuRoC MAV sequence.
2. `apps/qnx-slam` reads `mav0/cam0/sensor.yaml` for the pinhole intrinsics and
   distortion, and `mav0/cam0/data.csv` for timestamped PNG names.
3. Each PNG is decoded with the pure-Rust `image` crate into
   `kornia_image::Image<u8, 1>`.
4. `SlamSystem::process_image(timestamp_sec, &image)` tracks the frame and
   returns `TrackingResult { pose_world_to_cam, status, skip }`.
5. The camera pose is written as a TUM row:
   `timestamp_ns tx ty tz qx qy qz qw`.
6. Per-frame wall time is written to `latency.csv`; the summary prints p50,
   p95, p99, max, and 30 Hz deadline misses.

## Why a custom runner

`kornia-slam-app` is a full application: Rerun streaming, terminal UI, MCAP
sessions, live OAK-D/UVC cameras. Those are useful on a workstation and mostly
irrelevant to a QNX port. The runner keeps the QNX dependency surface to the
estimator and a pure-Rust image decoder.

## Telemetry path

The QNX target has no display and no Rerun dependency.

`apps/qnx-slam/src/telemetry.rs` writes newline-delimited JSON on stdout:
rig, frame pose/timing, keypoints, map points, and a summary.

The host reads that stream over SSH and `tools/rerun_bridge.py` logs it to
Rerun. The bridge loads the matching PNG from the host dataset, so images do
not cross the network.

```text
QNX runner  ──stdout JSON──►  ssh  ──►  rerun_bridge.py  ──►  Rerun viewer
```

`scripts/rerun-demo.sh` deploys the binary and starts the pipe. Telemetry is
best-effort: a broken pipe disables the stream instead of failing the run.

## QNX-specific pieces

- `scripts/qnx-build.sh` sources `qnxsdp-env.sh`, then builds
  `--target x86_64-pc-qnx -Zbuild-std=std,panic_abort`.
- `.cargo/config.toml` points the target linker at `qcc` and sets
  `CC`/`CXX`/`AR` for any C build scripts in the dependency graph.
- `apps/qnx-slam/src/rt.rs` calls `sched_setscheduler(0, SCHED_FIFO, ...)`.
- `scripts/build-vm.sh` creates the QNX 8.0 x86_64 QEMU image with SSH access.
- `scripts/qnx-run.sh` strips the binary, copies it over SSH, and runs it.

## What is not ported

- Rerun visualization (host-only).
- GStreamer and turbojpeg (optional in `kornia-io`; not used here).
- Live camera drivers.
- The upstream TUI and MCAP session recorder.

These are deliberately out of scope for the four-day demo. If the monocular
path is solid, stereo and IMU configs are the next extension.
