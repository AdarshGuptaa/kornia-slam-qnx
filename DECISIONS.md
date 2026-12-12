# Development decisions

This is the "why" record for `kornia-slam-qnx`.

It complements the other project documents:

| Document | Purpose |
|---|---|
| `README.md` | Submission-facing overview, build/run instructions, results |
| `PORTINGPLAN.md` | Forward-looking workstreams, milestones, benchmark matrix |
| `PORTING.md` | Chronological technical change log, with exact commands |
| `DECISIONS.md` | This file: why each choice was made, what was rejected, and what it cost |

The goal is that another person can pick up the repo and understand not only
what changed, but why the current shape is the way it is.

## Timeline

| Date | Milestone |
|---|---|
| 2026-12-11 | QNX Everywhere license accepted, QNX SDP 8.0 installed |
| 2026-12-11 | Repo scaffolded, upstream pinned, public GitHub repo created |
| 2026-12-11 | Upstream nightly + `-Zbuild-std` cross-compile passes |
| 2026-12-11 | Two dependency patches: `getrandom`, `atomic-wait` |
| 2026-12-11 | QNX QEMU image built; VM booted through Docker + KVM |
| 2026-12-11 | First QNX SLAM run; 25 Hz / 20 Hz timing results |
| 2026-12-12 | Full 2912-frame EuRoC `V1_01_easy` benchmark on Linux and QNX |
| 2026-12-12 | Live Rerun telemetry bridge, tests, screenshot |
| 2026-12-12 | VM rebuilt with 20,000 data inodes for the full dataset |

## Decision log

### A. Scope and upstream

#### D-001 — Port the kornia-slam library, not the full application

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** `kornia-slam-app` includes Rerun, a terminal UI, MCAP sessions,
  OAK-D/UVC camera support, and serialization. The QNX demo needed the
  estimator, not the workstation application.
- **Decision:** Build `apps/qnx-slam`, a small runner around
  `kornia_slam::SlamSystem`. Do not build `kornia-slam-app` for QNX.
- **Alternatives:**
  - Build the full app for QNX: high dependency surface and likely days of
    porting for TUI, Rerun, MCAP, and camera crates.
  - Use the v0.1.0 Linux release binary: not a QNX binary.
  - Port the whole workspace: unnecessary for the demo.
- **Why:** The hackathon is judged on a working QNX port, not on porting the
  workstation UI. The estimator is the meaningful part.
- **Consequences:** The QNX demo is monocular and has no loop closure or live
  camera. Stereo/IMU/VIO remain host-side or future work.

#### D-002 — Pin kornia-slam main, not the v0.1.0 release

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** The latest release is `v0.1.0` (2026-09-27); main is 0.2.0 and
  contains newer fixes. The app and library APIs were still moving.
- **Decision:** Pin the git dependency to
  `a2b672d568f50019fffb2ae3603a1dbb9f29fb2b` and record the SHA in the README.
  Pin the matching `kornia-rs` revision `1740a108...`.
- **Alternatives:** Tag `v0.1.0` (stable but older); a floating `main`
  dependency (unreproducible).
- **Why:** Reproducibility without giving up the latest code.
- **Consequences:** Every build uses the same upstream commits. Updating is a
  deliberate one-line change.

#### D-003 — Fresh port repository, not a fork

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** The hackathon's Open-Source Contribution & Ports rules require a
  new repository containing the porting layer, QNX build files, and docs. The
  upstream must be referenced by URL, not by including its history.
- **Decision:** Create `AdarshGuptaa/kornia-slam-qnx` as a fresh public repo,
  Apache-2.0, with kornia-slam as a git dependency.
- **Alternatives:** Fork upstream; vendor the full upstream tree.
- **Why:** Complies with the rules and keeps the port small.
- **Consequences:** No upstream history in the repo. The README and `NOTICE`
  carry attribution.

---

### B. Rust toolchain

#### D-004 — Use upstream nightly plus `-Zbuild-std`, not QNX's Rust package

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** QNX's packaged Rust compiler was reported as 1.85.1. kornia-slam
  requires Rust 1.89 for the libraries and 1.91 for the app. The QNX 8 target
  in current upstream Rust is `x86_64-pc-qnx`, a tier-3 target with no prebuilt
  standard library.
- **Decision:** Use `nightly-2026-11-09` with `rust-src`, target
  `x86_64-pc-qnx`, and `-Zbuild-std=std,panic_abort`. Link with QNX `qcc`.
- **Alternatives:**
  - QNX's 1.85.1 compiler + an older kornia-slam subset: loses the current
    code and still needs work.
  - Ferrocene's QNX SDK: prebuilt `rust-std`, but availability and licensing
    were not guaranteed under the free QNX Everywhere license.
  - Build a custom compiler: unnecessary; only the target std was missing.
- **Why:** It is the only free path that supports kornia-slam's MSRV and the
  QNX 8 target. The QNX 8 tailscale port (November 2026) uses the same
  toolchain approach.
- **Consequences:** The first build compiles the QNX standard library from
  source. The nightly is pinned because tier-3 QNX support can regress. The
  explicit downgrade-vs-nightly trade-off is recorded in D-033.

#### D-033 — Do not downgrade kornia-slam to match QNX's Rust 1.85

- **Date:** 2026-12-11
- **Status:** accepted
- **Note:** Recorded after the first 32 entries; kept next to D-004 because it
  is the same trade-off.
- **Context:** QNX's packaged Rust toolchain is 1.85.1 and ships a prebuilt
  standard library for `x86_64-pc-nto-qnx800`. Current kornia-slam requires
  1.89 for the libraries and 1.91 for the app. The tempting alternative was to
  pull kornia-slam and kornia-rs back to versions that build on 1.85.1, which
  would remove the nightly compiler and `-Zbuild-std` from the critical path.
- **Decision:** Keep the current kornia-slam (pinned main) and use upstream
  `nightly-2026-11-09` with `-Zbuild-std=std,panic_abort` for
  `x86_64-pc-qnx`. Do not downgrade the estimator.
- **Alternatives:**
  - **QNX Rust 1.85.1 + older kornia-rs + a custom runner.** kornia-rs
    `v0.1.10` has MSRV 1.76, so it builds on 1.85.1. But that is not
    kornia-slam; it would mean writing the visual-odometry pipeline against
    older crates.
  - **QNX Rust 1.85.1 + an early 2025 kornia-slam commit.** We checked the
    releases: `v0.1.0` (2026-09-27) already requires 1.89, and main is 1.89.
    There is no released kornia-slam version that fits 1.85.1. An early commit
    would have an older API, missing fixes, and its own dependency problems.
  - **Stable Rust 1.100 with `RUSTC_BOOTSTRAP=1` and build-std.** It might
    compile, but it is an unsupported compiler configuration and not a stable
    path for a submission.
  - **Ferrocene's QNX SDK.** It provides a prebuilt `rust-std-x86_64-pc-qnx`,
    but availability and licensing under the free QNX Everywhere license were
    not guaranteed.
- **Why:**
  - No released kornia-slam version builds on QNX's 1.85.1.
  - Downgrading would trade a known toolchain problem for an older, less
    capable estimator and more porting work.
  - The nightly path is proven on QNX 8 by the November 2026 tailscale port
    and needed only two small dependency patches.
  - The current `SlamSystem` / `OrbSlam` API is what the runner uses; an early
    commit would require rewriting the runner.
- **Consequences:**
  - The nightly is pinned; a different nightly may regress tier-3 QNX support.
  - The first build compiles the QNX standard library from `rust-src`.
  - The target is `x86_64-pc-qnx`; the 1.85.1 package's
    `x86_64-pc-nto-qnx800` is a different, older fork.
  - The stable-QNX option remains a fallback only if the nightly path breaks
    and a much smaller demo is acceptable.

#### D-005 — `target_os = "qnx"`, not the old `"nto"`

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** QNX 8's upstream target uses `target_os = "qnx"`. QNX 7.1 used
  `"nto"` and `target_env = "nto71"`. Some crates still only know the old name.
- **Decision:** Write QNX patches against `target_os = "qnx"` and add `qnx`
  next to `nto` only where a crate has not been updated.
- **Alternatives:** Pretend QNX 8 is QNX 7 (`nto`) and reuse old patches.
- **Why:** The old `nto` path targets a different libc and network stack; it
  would hide real incompatibilities.
- **Consequences:** Two crates needed small patches. Most pure-Rust math and
  image crates needed none.

#### D-006 — Build-std is invoked by script, not globally in Cargo config

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** `[build] target = "x86_64-pc-qnx"` plus global `build-std` makes
  every host build rebuild the host standard library, slowing local tests.
- **Decision:** Keep `.cargo/config.toml` focused on the QNX linker and C
  toolchain; `scripts/qnx-build.sh` passes `--target x86_64-pc-qnx
  -Zbuild-std=std,panic_abort` explicitly. Host builds are normal.
- **Alternatives:** Put everything in `.cargo/config.toml` and override on the
  host; use separate workspaces.
- **Why:** Faster host iteration and a clear cross-build command.
- **Consequences:** The QNX build command is slightly longer; the script hides
  that.

---

### C. QNX SDP, VM, and deploy

#### D-007 — Install QNX SDP through QNX Everywhere and QSC

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** The hackathon requires QNX 8.0. QNX Everywhere provides a free
  non-commercial license. The QNX Software Center is the supported installer.
- **Decision:** Install the SDP at `~/qnx800` through QSC, including host tools
  and x86_64 target libraries. Skip the 20 GB QEMU Quick Start Target Image.
- **Alternatives:** Use the QNX Developer Desktop/QSTI; use a container image;
  skip the SDP and cross-compile elsewhere.
- **Why:** The SDP provides `qcc`, QNX headers/libs, and `mkqnximage`, which is
  exactly what the port needs.
- **Consequences:** The host needs the SDP sourced in every build shell. The
  repo uses `$HOME/qnx800/qnxsdp-env.sh` by default.

#### D-008 — Build the QNX image with `mkqnximage`, not the QSTI

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** The QSTI package is about 20 GB and boots a full desktop. The
  demo needs a headless target with SSH and a data partition.
- **Decision:** Use `mkqnximage --type=qemu --arch=x86_64` with a 4 GB data
  partition, 20,000 inodes, hostname `qnx-slam`, and an SSH public key.
- **Alternatives:** QSTI; a board BSP; a custom image from scratch.
- **Why:** Small, reproducible, headless, and scriptable.
- **Consequences:** `scripts/build-vm.sh` owns the image recipe. Rebuilding
  wipes the data partition.

#### D-009 — Boot QEMU through a container, not system libvirt

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** The host had no `qemu-system-x86` or libvirt, and `sudo` needed a
  password. The SDP's `mkqnximage --run` expects a host QEMU and libvirt bridge.
- **Decision:** Run QEMU inside a small Debian container (`scripts/qemu-docker`)
  with `/dev/kvm`, `--network host`, and user-mode networking. Forward host
  port 2222 to the VM's SSH port 22.
- **Alternatives:**
  - Install system QEMU/libvirt (still supported, needs sudo).
  - Conda-forge QEMU (no `qemu` package for linux-64 at the time).
  - Build QEMU from source (too slow for the window).
  - QSTI (too large and desktop-oriented).
- **Why:** It gives KVM-accelerated execution with no root and no host changes.
- **Consequences:** Docker is a runtime dependency for the default demo path.
  `scripts/qnx-vm.sh` remains for a system QEMU install.

#### D-010 — SSH is the deploy and control path

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** The VM is headless. The serial console is useful for boot
  messages but poor for repeated file copies and runs.
- **Decision:** Bake the host public key into the image with `--ssh-ident`; use
  `scp` for binaries/data and `ssh` for commands. `scripts/qnx-run.sh` wraps
  both.
- **Alternatives:** Serial console only; QNX qconn; a shared filesystem.
- **Why:** It is the normal target workflow and works over the Docker port
  forward.
- **Consequences:** The default Docker path is `ssh -p 2222 root@127.0.0.1`.
  The libvirt path uses port 22 and the VM's `192.168.122.x` address.

#### D-011 — 4 GB data partition, then 20,000 inodes

- **Date:** 2026-12-11, revised 2026-12-12
- **Status:** accepted, revised
- **Context:** The first image used the default 3,000 inodes. Copying the full
  EuRoC sequence failed at 2,561 cam0 images with `scp: dest open ... Failure`.
- **Decision:** Keep the 4 GB data size; add `--data-inodes=20000` to
  `scripts/build-vm.sh`.
- **Alternatives:** Copy only cam0 (would fit, but limits future data); use a
  second disk; mount a host share.
- **Why:** 20,000 inodes comfortably holds the full sequence plus logs and
  future datasets, with no meaningful disk cost.
- **Consequences:** The VM image must be rebuilt once; the data partition is
  wiped. The README documents this.

---

### D. Dependency patches

#### D-012 — Patch `getrandom 0.3.4` for QNX

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** The QNX build failed with `target is not supported` from
  `getrandom 0.3.4`. `getrandom 0.4.4` already supports QNX.
- **Decision:** Vendor 0.3.4 in `patches/getrandom-0.3.4` and:
  - add `target_os = "qnx"` to the `/dev/urandom` backend;
  - add QNX to the `libc` dependency target table;
  - include `qnx` in the `__get_errno_ptr` branch.
- **Alternatives:**
  - Force the `rdrand` backend with a cfg: works on x86_64 QEMU, but uses CPU
    RNG instead of the OS CSPRNG.
  - Upgrade the dependency: `rand`'s version range does not allow 0.4.
  - Drop `rand`: kornia-slam's RANSAC needs it.
- **Why:** QNX has `/dev/urandom`; using the same file backend as the other
  Unix targets is the correct fix, and upstream 0.4 already does it.
- **Consequences:** A 292 KB vendored crate and a `[patch.crates-io]` entry.
  This is an upstream PR candidate.

#### D-013 — Patch `atomic-wait 1.1.0` with a QNX spin backend

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** `atomic-wait` has backends for Linux futex, macOS, Windows, and
  FreeBSD, but none for QNX. The QNX build failed with
  `cannot find module or crate platform`. `cargo tree -i atomic-wait` shows it
  is used by `spindle`, the worker pool pulled in by `faer`.
- **Decision:** Vendor 1.1.0 and add `src/qnx.rs`: spin on the atomic value;
  wake functions are no-ops because the waiter polls.
- **Alternatives:** Implement a blocking QNX backend (POSIX condvar, or a
  QNX-specific wait if available); use a global mutex/condvar; remove the
  dependency.
- **Why:** A spin is the smallest correct fallback for the demo. The critical
  sections are worker parking, not the SLAM math itself.
- **Consequences:** A deliberate shortcut with a comment in `qnx.rs`. It can
  burn CPU while faer workers are idle and should be replaced by a blocking
  primitive before production. It may affect idle CPU and jitter under load.
  Upstream PR candidate.

#### D-014 — Keep patches local and explicit

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** Forking kornia-slam or all dependencies would violate the
  "reference upstream by URL" rule and make updates hard.
- **Decision:** Only the two crates that fail get local patches, under
  `patches/`, with `[patch.crates-io]` entries and a `PATCH.md` each.
- **Alternatives:** Fork the whole dependency tree; use `[replace]`; patch
  kornia-rs instead.
- **Why:** Small, reviewable, reproducible, and easy to upstream.
- **Consequences:** `Cargo.lock` records the path patches. Every patch has a
  documented reason.

---

### E. Runner and tuning

#### D-015 — Read EuRoC cam0 directly; no kornia-io/GStreamer

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** `kornia-io` supports GStreamer, turbojpeg, and V4L2. None are
  needed to replay PNGs, and they add native porting surface.
- **Decision:** Parse `sensor.yaml` with `serde_yaml`, `data.csv` with
  `std::io`, and PNGs with the pure-Rust `image` crate.
- **Alternatives:** Use `kornia-io` (more features, more dependencies); use
  OpenCV; use raw frames.
- **Why:** Pure-Rust dependencies cross-compile with no C library work.
- **Consequences:** The runner is EuRoC-specific and monocular. Adding TUM or
  video would need a new source reader.

#### D-016 — Default to monocular `OrbSlam`; tune keypoints in Rust

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** `SystemConfig::default()` selects `OrbSlam` with monocular
  cameras. The RON configs can set stereo/IMU, but the runner has no IMU/stereo
  source path yet.
- **Decision:** Use the default config and set
  `frontend.n_keypoints = --keypoints`. Do not add VIO/stereo until the
  monocular path is solid.
- **Alternatives:** Start with stereo+IMU (more code, more failure modes);
  use `Vio` (requires rectified stereo + IMU).
- **Why:** Smallest path to a working QNX SLAM result.
- **Consequences:** No loop closure, no IMU. The full-sequence ATE is 1.2–1.5 m
  monocular; the upstream stereo+IMU numbers are not comparable.

#### D-017 — Add `--scale` and `--keypoints` instead of lowering the frame rate

- **Date:** 2026-12-11
- **Status:** accepted; the timing numbers below are pre-end-to-end (see D-035)
- **Context:** Native 752×480 monocular ORB took about 39 ms per frame on the
  host, missing 30 Hz. The QNX VM is slower and jitterier.
- **Decision:** Add `--scale` (resize image and intrinsics together) and
  `--keypoints` (ORB budget). Use 0.5 scale and 400 keypoints for the demo.
- **Alternatives:** Run at 15 Hz; use fewer frames; crop the image; change the
  ORB pyramid.
- **Why:** Scaling keeps the geometry consistent (intrinsics scale with the
  image) and gives a large speedup with a modest accuracy cost.
- **Consequences:** 0.5/400 at 25 Hz misses 1/300 frames on the 300-frame
  window and 22/2912 on the full sequence. The native profile remains available
  for accuracy comparisons.

#### D-018 — Demo at 25 Hz; report 20 Hz and 30 Hz honestly

- **Date:** 2026-12-11
- **Status:** superseded by D-034; 20 Hz is now the native headline, 25/30 are stress.
- **Context:** 30 Hz shows keyframe/local-mapping bursts. 20 Hz is clean but
  slower. 25 Hz is a credible sensor rate with almost no misses.
- **Decision:** Use 25 Hz for the live demo and video. Report 20 Hz (zero
  misses in the 300-frame window) and 30 Hz (23/300 late) in the results.
- **Alternatives:** Claim 30 Hz and hide the tail; use 20 Hz only.
- **Why:** It is the honest trade-off and still looks real-time.
- **Consequences:** The README and results tables show all three rates.

#### D-019 — `SCHED_FIFO` through libc, priority 10

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** The QNX story needs a real-time scheduling policy, not just a
  fast binary.
- **Decision:** `--sched-fifo` calls `sched_setscheduler(0, SCHED_FIFO, ...)`
  via `libc` on Unix; Windows is a no-op. Use priority 10.
- **Alternatives:** QNX-specific APIs only; no scheduling change; a separate
  real-time thread with a message queue.
- **Why:** POSIX `SCHED_FIFO` is available on QNX and Linux, so the same code
  can be compared on both.
- **Consequences:** Needs root on the QNX VM (it runs as root). Priority 10 is
  the QNX default; a stress test should use a higher priority.

#### D-020 — TUM trajectory + latency CSV, separate from telemetry

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** The benchmark needs a standard trajectory format and per-frame
  timing; the Rerun demo needs a different, richer stream.
- **Decision:** Always write `traj.txt` (TUM) and `latency.csv`; telemetry is
  optional and separate.
- **Alternatives:** Only telemetry; only CSV; write Rerun directly from QNX.
- **Why:** The files are portable, easy to score with `evo`, and survive a
  telemetry failure.
- **Consequences:** The runner writes three outputs; the bridge reads only the
  optional JSON stream.

---

### F. Telemetry and Rerun

#### D-021 — Do not run Rerun on QNX; stream JSON over SSH

- **Date:** 2026-12-12
- **Status:** accepted
- **Context:** The QNX target is headless. The Rerun Rust SDK pulls Tokio,
  gRPC, TLS, and a large dependency graph. Building it for QNX would be a
  separate porting project.
- **Decision:** The QNX runner prints newline-delimited JSON on stdout. SSH
  carries it to the host. `tools/rerun_bridge.py` logs it to Rerun.
- **Alternatives:**
  - Build the Rerun crate for QNX: high risk, days of work.
  - QNX TCP JSON to a host bridge: extra networking code; no benefit over SSH.
  - File replay only: not live.
- **Why:** It uses the already-proven SSH path, adds no QNX networking code,
  and keeps the QNX dependency surface at `std` plus `serde_json`.
- **Consequences:** Telemetry is live but tied to the SSH session. Images stay
  on the host; the bridge loads them by frame index.

#### D-022 — Keep images on the host; send only pose, timing, keypoints, map points

- **Date:** 2026-12-12
- **Status:** accepted
- **Context:** Sending 752×480 PNGs over the SSH pipe would dominate bandwidth
  and add latency.
- **Decision:** The host already has the same EuRoC dataset. The bridge maps
  the frame index to the PNG and logs it locally.
- **Alternatives:** Send compressed images from QNX; send only keyframes;
  send a video stream.
- **Why:** The telemetry link stays small and the visualization is richer.
- **Consequences:** The host dataset must match the QNX dataset. The bridge
  needs `--data` and Pillow.

#### D-023 — Mirror the upstream app's Rerun entity layout

- **Date:** 2026-12-12
- **Status:** accepted
- **Context:** `kornia-slam-app` already has a Rerun layout in
  `apps/kornia-slam-app/src/utils.rs`.
- **Decision:** Use the same entity names: `image`, `image/keypoints`,
  `world/trajectory`, `world/camera`, `world/camera/pinhole`,
  `world/map_points`.
- **Alternatives:** Invent a new layout; log everything under one entity.
- **Why:** It matches upstream, so the demo is recognizable and the bridge can
  be compared with the app.
- **Consequences:** The Python bridge uses Rerun 0.29.2, the same version as
  the app.

#### D-024 — Telemetry is best-effort and synchronous for the demo

- **Date:** 2026-12-12
- **Status:** accepted
- **Context:** A full production design would put telemetry on its own thread
  with a bounded queue so a slow link cannot block SLAM.
- **Decision:** For the demo, write JSON synchronously from the main loop. A
  broken pipe disables telemetry; a slow reader can backpressure the runner.
  Map points are capped at 5,000 and sent on keyframes.
- **Alternatives:** Bounded queue + telemetry thread now; drop telemetry
  entirely.
- **Why:** At 20 Hz with small JSON payloads and a fast local bridge,
  synchronous writes are fine, and the code stays simple. The broken-pipe
  failure mode is handled.
- **Consequences:** A slow reader can block the SLAM loop. This is documented
  as a `shortcut:` in the code and as a production follow-up; the measured
  telemetry-on run used the fast local bridge, not a slow sink.

#### D-025 — Add tests at three levels

- **Date:** 2026-12-12
- **Status:** accepted
- **Context:** Telemetry adds serialization, pose conversion, and a Python
  bridge; all can fail silently.
- **Decision:**
  - Rust unit tests for JSON serialization, quaternion order, pose inversion,
    and broken-pipe handling.
  - Python unit tests for frame path parsing, quaternion normalization,
    dry-run counts, and the CLI.
  - `scripts/test-telemetry.sh` for the Rust + Python suites and a 10-frame
    end-to-end pipe.
- **Alternatives:** Only manual testing; only an integration test.
- **Why:** The unit tests are fast and dataset-independent; the pipe test
  catches integration regressions.
- **Consequences:** 5 Rust tests and 4 Python tests currently pass. There is no
  CI workflow yet.

---

### G. Benchmarks

#### D-026 — Score with `evo` and the upstream `evaluate.py`

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** ATE/RPE must be comparable to published EuRoC numbers.
- **Decision:** Vendor `scripts/eval/evaluate.py` as `bench/evaluate.py` with
  attribution, and use `evo` in a local `.venv`.
- **Alternatives:** Write a custom aligner; use only visual inspection.
- **Why:** `evo` is the standard tool, and the upstream script handles EuRoC
  timestamps and ground truth.
- **Consequences:** `bench/requirements.txt` pins `evo` and `numpy`; scoring is
  a host-side step.

#### D-027 — Benchmark the full sequence, not only the startup window

- **Date:** 2026-12-12
- **Status:** accepted; timing and ATE numbers below are from the earlier fixed-rate runs. See D-034/D-035 for native 20 Hz and end-to-end results.
- **Context:** The first results used 300 frames. That is a bring-up check, not
  a SLAM benchmark.
- **Decision:** Run the full 2912-frame `V1_01_easy` sequence on Linux and QNX,
  at 25 and 30 Hz, and report tracked %, ATE SE(3)/Sim(3), RPE, and late
  frames.
- **Alternatives:** Keep the 300-frame window; use only one rate.
- **Why:** A full sequence is the credible unit; the startup window hides
  drift and tracking loss.
- **Consequences:** Full results: Linux 25 Hz ATE 1.282 m, QNX 25 Hz 1.543 m,
  QNX 30 Hz 1.353 m. The QNX 30 Hz run scores better than 25 Hz because the
  asynchronous map and RANSAC made different choices; this is documented, not
  hidden.

#### D-028 — Do not claim QNX is faster than Linux

- **Date:** 2026-12-12
- **Status:** superseded by D-041
- **Context:** QNX runs in QEMU; Linux runs bare metal. Raw wall time is not a
  fair comparison.
- **Decision:** Claim accuracy parity and bounded lateness, label QEMU vs bare
  metal, and do not present QNX as a throughput win.
- **Alternatives:** Compare QNX-QEMU to Linux-QEMU (more setup); run QNX on a
  Raspberry Pi 5 (no hardware available).
- **Why:** The honest claim is determinism, not speed.
- **Consequences:** The benchmark tables include platform labels and a
  fairness note. D-041 replaces the bare-metal comparison with an identical-VM
  pair and drops the accuracy-parity claim.

#### D-029 — External SLAM pipelines are literature-only for now

- **Date:** 2026-12-12
- **Status:** accepted
- **Context:** Basalt, ORB-SLAM3, OpenVINS, and VINS-Fusion have their own
  build systems and configs. Porting them to QNX is out of scope.
- **Decision:** Compare against published Basalt numbers in upstream
  `STATUS.md` and ORB-SLAM3 paper numbers, clearly labelled. Optional host-only
  Docker runs are future work.
- **Alternatives:** Run one external pipeline live on Linux; port one to QNX.
- **Why:** The four-day window belongs to the QNX port, not to porting other
  SLAM stacks.
- **Consequences:** The comparison is contextual, not measured on this host.

---

### H. Repository and hackathon

#### D-030 — Public Apache-2.0 repo with the license visible in About

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** The hackathon requires a public open-source repo with a
  detectable license and a new repo created during the submission period.
- **Decision:** Create `AdarshGuptaa/kornia-slam-qnx` as a fresh public repo
  with the Apache-2.0 `LICENSE` at the root and a `NOTICE` for upstream
  attribution.
- **Alternatives:** MIT; GPL; a fork.
- **Why:** Matches upstream and satisfies the rules. GitHub detects the license
  in the About section.
- **Consequences:** The repo is public, licensed, and has topics. The Devpost
  submission and video are still pending.

#### D-031 — Put the "verify QNX" evidence in the README

- **Date:** 2026-12-11
- **Status:** accepted
- **Context:** The rules ask entrants to identify the files, functions, output,
  or demonstration that prove the QNX connection.
- **Decision:** Add a "Verify the QNX connection" section naming
  `.cargo/config.toml`, `rust-toolchain.toml`, `scripts/qnx-build.sh`,
  `scripts/build-vm.sh`, `scripts/qnx-run.sh`, `apps/qnx-slam/src/rt.rs`, and
  `PORTING.md`.
- **Alternatives:** Rely on the video alone; bury the evidence in `PORTING.md`.
- **Why:** Reviewers can verify without reverse-engineering the repo.
- **Consequences:** The README is longer but submission-friendly.

#### D-032 — Store the Rerun demo screenshot in the repo

- **Date:** 2026-12-12
- **Status:** accepted
- **Context:** The Rerun screenshot is strong visual evidence of the QNX
  telemetry path.
- **Decision:** Store it at `docs/img/rerun-demo.jpg` and embed it in
  `README.md` and `docs/results.md`.
- **Alternatives:** Link to an external image host; omit it.
- **Why:** The repo is self-contained and the image is small (194 KB).
- **Consequences:** The README has a `## Demo` section at the top.

---

### I. Native pacing and QNX experiments

#### D-034 — Native EuRoC is 20 Hz; 25/30 Hz are stress

- **Date:** 2026-12-12
- **Status:** accepted
- **Context:** EuRoC cam0 timestamps are 50 ms apart. The first benchmark used
  `--rate 25` and `--rate 30` as if they were the dataset rate. They are
  1.25× and 1.5× stress replays. Fixed-rate pacing without dropping late
  frames can accumulate lateness after overruns, partially catch up, then
  re-accumulate.
- **Decision:** Make `--pace timestamps` the native mode and use 20 Hz as the
  headline. Keep 25/30 Hz as explicitly labelled stress runs. Do not drop late
  frames by default; `--drop-late` is available for a real-time variant. This
  supersedes D-018's 25 Hz demo profile.
- **Alternatives:** Keep 25 Hz as the headline; use only fixed rate; use the
  upstream app's `--pace-timestamps` instead of the runner.
- **Why:** The sensor rate is 20 Hz. A 25 Hz result answers a stress question,
  not the native-deadline question.
- **Consequences:** The native table is 20 Hz. The 25/30 rows are stress and
  must not be described as the EuRoC rate. The fixed-rate `missed` count
  includes accumulated lateness; `proc_misses` isolates estimator cost.

#### D-035 — Measure end-to-end deadline, not only estimator time

- **Date:** 2026-12-12
- **Status:** accepted
- **Context:** The old `process_ms` wrapped only `SlamSystem::process_image`.
  It excluded PNG decode, resize, and trajectory output. The old `misses`
  compared that partial time to the period, so it could report a clean run
  while the full frame loop was late.
- **Decision:** Record `decode_ms`, `process_ms`, `work_ms`, and
  `lateness_ms`. `work_ms` is time after the scheduled point; `lateness_ms`
  includes schedule backlog. `missed` means output more than one period after
  scheduled arrival, or a decode/process failure. Keep `proc_misses` as the estimator-only metric.
- **Alternatives:** Keep the old metric; measure only wall-clock wall time;
  use upstream's latency report.
- **Why:** A deadline belongs to the whole frame, not one function. On the new
  QNX 30 Hz run, the old process-only metric would report 946 misses; the
  end-to-end metric reports 2401 because the schedule also accumulated an
  ~19 s backlog.
- **Consequences:** Higher and more credible missed counts. The latency CSV
  changed shape; docs and scripts use the new columns.

#### D-036 — `mlockall` is a flag, not an unconditional default

- **Date:** 2026-12-12
- **Status:** accepted
- **Context:** A real-time loop should not take page faults mid-frame. QNX and
  Linux both expose `mlockall`. On QNX, `getrusage(ru_maxrss)` is not
  populated, so the runner cannot report RSS there.
- **Decision:** Add `--mlockall`; report Linux RSS; print `n/a` on QNX and use
  `pidin -p qnx-slam memory` for a code/data/stack snapshot.
- **Alternatives:** Always lock memory; no memory metric; parse `/proc`.
- **Why:** Locking is correct for production but requires a memory-lock
  ability and can fail; a flag keeps normal runs flexible.
- **Consequences:** `mlockall` succeeds on the QNX root VM and the Linux host.
  No measurable win without memory pressure, so it is documented as a
  configuration improvement, not a benchmark win.

#### D-037 — Fault injection belongs in the runner

- **Date:** 2026-12-12
- **Status:** accepted
- **Context:** Sensor dropout and corrupted frames are normal failure modes.
  They must be tested without editing the dataset or the estimator.
- **Decision:** Add `--drop-every`, `--blank-every`, `--delay-every`,
  `--delay-ms`, and `--drop-late`.
- **Alternatives:** External scripts that rewrite `data.csv`; a separate fault
  proxy; no fault tests.
- **Why:** The flags are deterministic, small, and keep the same dataset and
  binary. They exercise the real timestamp gaps and black frames.
- **Consequences:** QNX 300-frame native: drop → 1 missed, blank → 0 missed,
  100 ms delay every 50th → 23 missed. The estimator recovered from drop and
  blank; delay showed directly in lateness.

#### D-038 — Prove `SCHED_FIFO` with a QNX CPU hog

- **Date:** 2026-12-12
- **Status:** accepted
- **Context:** A port that runs only when idle does not demonstrate the QNX
  value. The claim needs a controlled load and a comparison.
- **Decision:** Add `apps/qnx-hog` (multi-thread busy loop at `SCHED_RR` 10),
  `scripts/qnx-stress.sh`, and run the SLAM loop with and without
  `SCHED_FIFO`. The script verifies the hog is running and keeps distinct
  artifacts per configuration.
- **Alternatives:** Use host-side load; shell busy loops; no stress test.
- **Why:** It isolates QNX scheduler behavior from host load and uses the same
  binary, dataset, rate, and frame count on both sides.
- **Consequences:** 4 hog threads: no FIFO → 300/300 missed, p50 work
  154.9 ms, p50 late 11.5 s, p99 late 29.7 s; FIFO 20 → 3/300 missed,
  p50 work 30.4 ms, p99 late 49.5 ms. Both runs use `mlockall`. This is the
  strongest QNX-specific result. The hog is a busy-spin shortcut, not a power
  benchmark.

#### D-039 — Measure QNX message passing directly

- **Date:** 2026-12-12
- **Status:** accepted
- **Context:** A real robot would split sensor replay and SLAM into processes.
  The QNX IPC cost is part of that design.
- **Decision:** Add `apps/qnx-msg`, a **same-process**, 64-byte `MsgSend` /
  `MsgReceive` / `MsgReply` round-trip benchmark.
- **Alternatives:** Integrate the split into the SLAM runner now; use TCP;
  cite QNX docs only.
- **Why:** It is small, QNX-native, and gives a measured number without
  destabilising the working SLAM path.
- **Consequences:** 10,000 iterations: p50 3.97–4.01 µs, p99 7.68–8.02 µs
  across two runs; one run had a 677 µs outlier. This is not the full
  cross-process sensor→SLAM handoff; that remains future work.

#### D-040 — Scope the “all QNX improvements” pass honestly

- **Date:** 2026-12-12
- **Status:** accepted
- **Context:** The request was to do all QNX-specific improvements. A resource
  manager, priority-inheritance test, hypervisor demo, real hardware, and a
  Windows row are all valuable but not feasible in one pass.
- **Decision:** This pass covers native pacing, end-to-end metrics, mlockall,
  fault injection, CPU-hog stress, and message-passing latency. Resource
  manager, priority inheritance, hypervisor, and hardware remain documented
  next steps.
- **Alternatives:** Attempt everything and risk the working port; ignore the
  missing pieces.
- **Why:** Depth on the real-time path is more valuable than a half-built
  resource manager.
- **Consequences:** The README and `docs/results.md` state what is measured
  and what is not. The review subagent is asked to check for overclaims.

#### D-041 — Benchmark Linux in the same QEMU guest shape as QNX

- **Date:** 2026-12-12
- **Status:** accepted
- **Context:** The first comparison ran QNX in a 4-vCPU / 2 GB QEMU guest with
  `SCHED_FIFO`, but Linux on the 16-thread host with CFS. That mixes
  virtualization, core count, RAM, and scheduler policy, so it cannot support
  an OS-level claim.
- **Decision:** Boot Ubuntu 24.04.5 in the same `qnx-qemu` container with
  `-smp 4 -m 2G -cpu host`, cpuset 4–11, `SCHED_FIFO` 10, and `mlockall`.
  Run native 20 Hz, fixed 25 Hz, and fixed 30 Hz on the full sequence. Keep
  bare-metal Linux as a hardware reference.
- **Alternatives:** Pin bare-metal Linux to the same CPUs only; compare only
  within QNX; remove the Linux comparison.
- **Why:** Both guests then share virtualization, vCPU count, RAM, host CPU
  set, scheduler, and memory locking. The remaining differences are the guest
  OS/kernel and QNX’s IDE disk versus Linux virtio.
- **Consequences:** In the identical VM, Linux misses 0/2912 at native 20 Hz,
  0/2912 at 25 Hz, and 29/2912 at 30 Hz; QNX misses 12, 290, and 2401. Linux
  produced the same trajectory at every rate, while QNX’s native/25 Hz runs
  have one jump and higher yaw RPE. Under four CPU hogs at native 20 Hz, FIFO
  20 gives QNX 3/300 missed and Linux 17/300; without FIFO, QNX misses 300 and
  Linux 299, with a 30 s vs 78 s tail. QNX native repeats vary with cache
  state: warm 12/17 missed, cold 128. The README and results now lead with the
  same-VM pair; the old bare-metal-vs-QNX framing is removed.

#### D-042 — Explain the QNX gap by I/O and worker overhead, not the scheduler

- **Date:** 2026-12-12
- **Status:** accepted
- **Context:** The identical-VM comparison shows QNX slower per frame, and the
  native result varies from 12 to 128 misses. Reporting only the best run or
  calling the QNX scheduler weak would both be wrong: under four CPU hogs,
  QNX FIFO misses 3/300 while Linux FIFO misses 17/300.
- **Decision:** Record the decode/process split, the warm/cold repeat spread,
  and the fixed-rate backlog. Attribute the baseline gap to the IDE-vs-virtio
  disk and QNX worker/thread overhead (including the `atomic-wait` spin
  fallback). Treat the 25/30 Hz misses as schedule backlog, not per-frame cost.
- **Alternatives:** Report only the warm 12-miss run; claim QNX scheduling is
  worse; lower keypoints to hide the gap.
- **Why:** The data support a throughput/disk explanation, while the hog result
  supports QNX’s priority scheduling. Mixing them would misstate both.
- **Consequences:** QNX native is reported as 12–17 warm / 128 cold, ATE
  1.498–1.525 m. QNX 30 Hz p50 work (34.2 ms) exceeds the 33.3 ms budget, so
  its 2401 late count is backlog. The next experiments are a virtio QNX disk
  and a blocking `atomic-wait` backend; neither is claimed as measured.

#### D-043 — Do not merge the buffered pipeline as a performance win

- **Date:** 2026-12-13
- **Status:** accepted
- **Context:** PR #1 (`feature/buffered-slam-pipeline`) adds opt-in image
  prefetch and asynchronous evidence/telemetry output. Its 300-frame QNX
  crosscheck looked promising, but the full-sequence feature comparison was
  unfinished and the combined mode was unstable.
- **Decision:** Do not merge PR #1 as-is and do not claim a prefetch speedup.
  Keep a prefetch-only extraction on `prefetch-only` (`813e028`) for follow-up.
  Async output and the combined mode are not merged.
- **Alternatives:** Merge both features behind flags; merge prefetch only as a
  performance improvement; close the PR.
- **Why:** On the 4-vCPU / 2-GB QNX guest, full 2,912-frame prefetch missed
  90 and 77 frames; serial missed 504 and 57. Prefetch lowers main-thread work
  by ~3 ms but raises estimator median by ~4 ms because the preparation worker
  inherits FIFO 10 and competes with the estimator. The combined mode missed
  45–100/300 with 17–31 input underruns.
- **Consequences:** PR #1 gets the crosscheck and a “do not merge as a
  performance win” recommendation. The next experiment is a lower-priority
  preparation worker or spare CPU capacity, followed by another full-sequence
  comparison. The submission does not depend on this feature.

## Rejected options

These were considered and deliberately not chosen.

| Option | Why rejected |
|---|---|
| QNX's packaged Rust 1.85.1 | Below kornia-slam's 1.89/1.91 MSRV |
| Downgrade kornia-slam to build on QNX Rust 1.85.1 | No released kornia-slam version fits; older API and more porting work |
| Ferrocene QNX SDK | Availability/licensing under QNX Everywhere was not guaranteed |
| Build a custom Rust compiler | Only the target std was missing; `build-std` is enough |
| Build `kornia-slam-app` for QNX | Rerun/TUI/MCAP/camera dependency surface too large for four days |
| Rerun Rust SDK on QNX | Tokio/gRPC/TLS porting risk; headless target |
| TCP telemetry bridge | Extra QNX networking code; SSH stdout is simpler and proven |
| Send images from QNX | Bandwidth and latency; the host already has the dataset |
| QSTI / QNX Developer Desktop | ~20 GB, desktop-oriented; `mkqnximage` is enough |
| System QEMU/libvirt via sudo | No passwordless sudo; Docker + KVM works without root |
| Conda-forge QEMU | No `qemu` package for linux-64 at the time |
| Copy only cam0 to the VM | Would fit inodes, but limits future datasets; 20k inodes is cleaner |
| Port ORB-SLAM3/Basalt/OpenVINS | Out of scope for the four-day window |
| Claim QNX is faster than Linux | QNX is virtualized; the honest claim is determinism |
| Run 25 Hz as the native EuRoC evaluation | EuRoC cam0 is 20 Hz; 25/30 Hz are stress replays |
| Keep process-only `misses` | Excludes decode and output; end-to-end lateness is the deadline |
| Always-on `mlockall` | Needs a memory-lock ability; a flag is safer |
| Integrate message passing into SLAM now | Deferred; the microbenchmark measures the path without destabilising the runner |

## Commit map

| Commit | What it added |
|---|---|
| `b05d0f0` | Repo scaffold, README, LICENSE, plan, runner skeleton |
| `f452e45` | `getrandom` and `atomic-wait` QNX patches |
| `5641fe6` | First successful `x86_64-pc-qnx` build |
| `9025dcd` | Scale/keypoint tuning and host baseline results |
| `2eda8a9` | VM scripts and no-root Docker QEMU path |
| `fa732b7` | QNX runtime results and Docker QEMU path |
| `5380c4e` | Docs updated with verified QNX results |
| `12ecd6e` | Live Rerun telemetry, tests, full-sequence benchmark |
| `7cf2a7f` | Rerun demo screenshot in README and results |
| `d4c271e` | Development decision log |
| `14f6077` | Downgrade-vs-nightly toolchain decision |
| `75d3a9d` | Native pacing, QNX stress, fault injection, IPC benchmarks |
| `c90c763` | Review fixes: retained artifacts, work/lateness split, RPE |
| `231561f` | Review follow-up: failure accounting, hog policy, metadata |
| `2d6d6ea` | Review close-out: failure stats, qnx-msg errors, metadata |
| `a7ad59a` | Record final review commit in decision log |
| `368fdce` | Identical-VM Linux benchmarks and Linux/QNX comparison |
| `9b0903a` | Record Linux VM benchmark commit |
| `14f57f6` | QNX cache variance and matched hog stress |

## Open decisions and next steps

| Topic | Current state | Next decision |
|---|---|---|
| Windows benchmark | Runner is portable; no MSVC run yet | Install Rust MSVC on the Windows partition and run the same 300/2912-frame window |
| Stereo/IMU/VIO | Runner is monocular only | Extend the runner or use the upstream app on the host |
| Second sequence | Only `V1_01_easy` downloaded | Fetch `MH_01_easy` from a mirror or the 12 GB Machine Hall archive |
| Stress test | Verified: FIFO 3/300 vs no-FIFO 300/300, both mlockall, retained artifacts | Add a priority-inheritance test and a QNX resource manager |
| Resource manager | Not implemented | `/dev/slam` exposing pose to other QNX processes |
| Priority inheritance | Not tested | A low-priority lock holder vs the tracker, with and without `PTHREAD_PRIO_INHERIT` |
| Hypervisor | Not implemented | SLAM VM beside a safety-controller VM |
| Real hardware | Not available | Raspberry Pi 5 QNX BSP + camera/IMU |
| Upstream PRs | Two local patches | Send `getrandom 0.3.4` and `atomic-wait 1.1.0` QNX patches upstream |
| Video and Devpost | Not recorded | Record <3 minutes, write the submission text, submit before 2026-12-15 14:00 EST |
| Collaborator | Repo is public; no collaborator added | Add the GitHub username and agree on branch ownership |

## Maintenance rule

When a decision changes, do not delete the old entry.

Add a new entry with the same number and a `superseded by` note, or add a new
number and mark the old one `superseded`.

The history of why the project changed is part of the porting work.
