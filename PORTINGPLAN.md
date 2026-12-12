# kornia-slam-qnx — Porting and Benchmark Plan

Status: draft, 2026-12-11
Deadline: 2026-12-15 14:00 EST / 2026-12-16 00:30 IST
Category: Open-Source Contribution & Ports
Upstream: https://github.com/kornia/kornia-slam @ `a2b672d568f50019fffb2ae3603a1dbb9f29fb2b`
Target repo: https://github.com/AdarshGuptaa/kornia-slam-qnx

## 1. Goal

Port kornia-slam's real-time monocular SLAM to QNX 8.0, run it on a QEMU x86_64
target, and show deterministic frame processing with measured latency and
jitter. Then benchmark accuracy and speed on QNX, Linux, and Windows, and
compare the kornia-slam pipelines against each other and against published
baselines.

Non-goals for the 4-day submission:

- full visual-inertial SLAM on QNX (monocular first, stereo/IMU only if time);
- porting ORB-SLAM3, Basalt, or OpenVINS to QNX;
- GPU acceleration;
- live camera input.

## 2. Why QNX

SLAM has a per-frame deadline. A missed deadline is a navigation failure, not a
slow frame. QNX gives:

- strict priority scheduling (`SCHED_FIFO`) for the tracking thread;
- deterministic message passing between a sensor-replay process and the SLAM
  process;
- measurable latency and jitter under load.

The demo is a replayed EuRoC sensor stream on QNX 8.0, not a live robot. That
is honest and accepted by the hackathon rules.

## 3. Constraints and decisions

| Item | Decision | Reason |
|---|---|---|
| QNX version | QNX SDP 8.0.x | Hackathon requires QNX 8.0 |
| Target | QEMU x86_64 (`mkqnximage`) | No hardware required; accepted |
| Rust | upstream `nightly-2026-11-09` | `x86_64-pc-qnx` is tier 3 |
| Target triple | `x86_64-pc-qnx` | Current upstream name |
| `target_os` | `qnx` | QNX 8 upstream, not the old `nto` fork |
| std | `-Zbuild-std=std,panic_abort` | No prebuilt rust-std for the target |
| Linker | QNX `qcc` 12.2.0 | Provided by the SDP |
| Upstream pin | kornia-slam `a2b672d...` (0.2.0 main) | Latest code; pinned by SHA |
| License | Apache-2.0 | Same as upstream |

QNX's packaged Rust compiler is 1.85.1. kornia-slam requires 1.89 for the
libraries and 1.91 for the app. Do not build the plan on the QNX package.

## 4. Repository layout

```
kornia-slam-qnx/
├── .cargo/config.toml          # x86_64-pc-qnx, qcc, build-std, CC/CXX/AR
├── .gitignore
├── Cargo.toml                  # workspace, pinned kornia-slam/kornia-rs
├── Cargo.lock
├── LICENSE                     # Apache-2.0
├── NOTICE                      # upstream attribution
├── README.md                   # submission-facing
├── PORTING.md                  # change log: every QNX patch and why
├── PORTINGPLAN.md              # this file
├── rust-toolchain.toml         # nightly-2026-11-09 + rust-src
├── apps/qnx-slam/
│   ├── Cargo.toml
│   └── src/main.rs             # EuRoC replay -> SlamSystem -> TUM trajectory
│   └── src/rt.rs               # SCHED_FIFO + latency stats, QNX-gated
├── scripts/
│   ├── qnx-run.sh              # scp + ssh runner
│   ├── build-vm.sh             # mkqnximage x86_64
│   └── fetch-demo-data.sh      # EuRoC download/check
├── bench/
│   ├── run.sh                  # one platform x pipeline x sequence
│   ├── score.py                # ATE/RPE via evo
│   └── README.md               # protocol and results table
└── docs/
    ├── architecture.md
    └── results.md              # plots, latency tables, notes
```

`PORTING.md` and `PORTINGPLAN.md` are different on purpose: the plan says what
we will do and who owns it; the log says what actually changed.

## 5. Toolchain notes

1. Host compiler: prebuilt nightly for Linux (`nightly-2026-11-09`).
2. Target std: built from `rust-src` with `-Zbuild-std`.
3. QNX libc, headers, linker: QNX SDP (`qcc`).
4. Dependency crates: compiled normally; patch only crates that assume
   `target_os = "linux"` or the old `"nto"`.

Crate patches go in `patches/<crate>-<version>.patch` with a `[patch.crates-io]`
entry. Each patch gets a row in `PORTING.md` and, if useful, an upstream PR.

## 6. Workstreams and ownership

| Workstream | Scope | Owner | Branch |
|---|---|---|---|
| A. Toolchain and VM | SDP, nightly, build-std, QEMU, SSH, deploy | Adarsh | `feat/toolchain` |
| B. Runner and data | EuRoC reader, `SlamSystem` loop, TUM output, RT thread | Adarsh + collaborator | `feat/runner` |
| C. Benchmarks | Linux/Windows/QNX matrix, evo scoring, plots | collaborator | `bench/matrix` |
| D. Submission | README, PORTING.md, video, Devpost text | Adarsh | `docs/submission` |

Coordination rules:

- Open a GitHub issue per task; labels: `area:toolchain`, `area:runner`,
  `area:bench`, `area:docs`, `blocked`.
- One branch per issue; PR into `main`; one approval.
- Shared files (`Cargo.toml`, `README.md`, `PORTINGPLAN.md`) change by PR only.
- Commit style: Conventional Commits. Small commits.
- Update the status table below at the end of each work block.

### Status

| Date | Workstream | State | Note |
|---|---|---|---|
| 2026-12-11 | A | done | SDP, QNX build, VM image, KVM boot, SSH all pass |
| 2026-12-12 | B | done | native 20 Hz, end-to-end metrics, mlockall, faults, hog, IPC |
| 2026-12-12 | C | in progress | full native/stress matrix; Linux parity VM done; Windows/stereo pending |
| 2026-12-12 | D | in progress | README, results, decision log published; video pending |

## 7. Milestones

### Day 0 — 2026-12-11 (today)

- QNX account and license (done), QSC download and SDP install.
- Create public repo, scaffold, README, LICENSE, NOTICE, plan.
- Install `nightly-2026-11-09` + `rust-src`.
- Build QEMU target, boot headless, SSH in.
- Rust hello world + `nalgebra`/`faer`/`rayon` smoke test on QNX.

Exit criterion: a Rust binary built on the host runs inside the QNX VM.

### Day 1 — 2026-12-12

- EuRoC reader and monocular `SlamSystem` runner, tested on Linux.
- Cross-compile the runner for `x86_64-pc-qnx`.
- First trajectory on QNX; compare with Linux output.
- Start `PORTING.md` with every patch.

Exit criterion: the same frame window produces a finite trajectory on Linux and
QNX.

### Day 2 — 2026-12-13

- `SCHED_FIFO` tracking thread at native 20 Hz; 25/30 Hz stress; per-frame
  work and lateness CSV.
- Stress test: background CPU load; deadline misses.
- Optional: split replay and SLAM into two QNX processes over a channel with a
  shared-memory frame buffer.

Exit criterion: latency p50/p95/p99 and deadline-miss count on QNX.

### Day 3 — 2026-12-14

- Linux and Windows benchmark runs on the same hardware.
- Pipeline matrix: mono OrbSlam, stereo OrbSlam, stereo+IMU Vio.
- Plots and `docs/results.md`.

Exit criterion: three-platform accuracy table and pipeline comparison.

### Day 4 — 2026-12-15

- README, PORTING.md, video (<3 min), Devpost text.
- Code freeze at 12:00 IST. Submit by 18:00 IST, hours before the deadline.

## 8. Benchmark plan

### 8.1 Questions

1. Does the QNX port preserve accuracy? Compare ATE/RPE with Linux and Windows
   on the same sequence and frame window.
2. Does QNX meet the native 20 Hz deadline under load? Report p50/p95/p99,
   lateness, and missed deadlines with and without a CPU hog.
3. How do kornia-slam pipelines compare? Mono OrbSlam, stereo OrbSlam,
   stereo+IMU Vio.
4. How does it compare with published systems? Basalt numbers from upstream
   `STATUS.md`; ORB-SLAM3 paper numbers. Literature only, clearly labelled.

### 8.2 Matrix

| Platform | Build | Binary | Sequences | Notes |
|---|---|---|---|---|
| QNX 8.0 QEMU x86_64 | cross | `apps/qnx-slam` | V1_01 | 4 vCPU, 2 GB, KVM, `SCHED_FIFO` |
| Linux QEMU x86_64 | native | `apps/qnx-slam` | V1_01 | same 4 vCPU, 2 GB, KVM, `SCHED_FIFO` |
| Linux (Pop!_OS 24.04) | native | `apps/qnx-slam` | V1_01 | bare metal, same CPU |
| Windows 11 | native MSVC | `apps/qnx-slam` + upstream app | same | bare metal, same CPU |

Sequences are EuRoC MAV. Use the same start frame and frame count on every
platform. The current demo is V1_01_easy, monocular cam0; MH_01 is next.

### 8.3 Metrics

- ATE SE(3) RMSE in metres (scale fixed); RPE 1 s and 10 s.
- Wall time for the run.
- Per-frame work and lateness: p50, p95, p99, max.
- `missed` (lateness > period) and `proc_misses` (estimator > period), native
  20 Hz and stress 25/30 Hz.
- CPU time per image (user + system), where available.
- Native 20 Hz: three runs, report the warm/cold spread. Fixed-rate full rows:
  one run per cell, labelled as single runs.

### 8.4 Protocol

- Same commit SHA, config, dataset, frame window, and binary flags everywhere.
- Record host facts: `uname -a`, CPU model, RAM, QEMU version, Rust version,
  QNX SDP version, compiler version.
- Pin the QEMU process with `taskset`; stop other heavy work during runs.
- QNX: `mkqnximage --type=qemu --arch=x86_64 --data-size=4000`; verify
  `-enable-kvm` in the generated QEMU command.
- Stress run: four `qnx-hog` busy-spin threads; verify the hog is running
  before recording the result. Windows: equivalent burner.
- Accuracy: `evo` (or upstream `scripts/eval/evaluate.py`) on the TUM file.
- Output layout: raw artifacts under `bench/runs/`; aggregate table in
  `bench/results.csv`.
- Keep `bench/results.csv` as the single machine-readable table.

### 8.5 Fairness caveat

The primary comparison runs QNX and Linux in identical 4-vCPU / 2 GB QEMU
guests with the same host CPU set, `SCHED_FIFO` 10, and `mlockall`. Bare-metal
Linux is a hardware reference. Raw wall time is not a fair "QNX is faster"
claim. State this in the README:

- accuracy is measured, not assumed equal; QNX yaw drift is higher in the
  native and 25 Hz runs;
- deadline behaviour is the QNX-specific result;
- QEMU timing is virtualized and labelled as such;
- QNX uses an IDE disk, Linux virtio; that residual is disclosed.
- QNX native is cache-sensitive: warm runs miss 12–17, a cold-cache run
  missed 128 because decode p99 rose from 8.1 to 20.8 ms. Report the range,
  not the best run.

The stricter same-QEMU comparison is now implemented. QNX on a Raspberry Pi 5
remains optional.

### 8.6 Other pipelines

- In-repo, fully measured: `OrbSlam` monocular, `OrbSlam` stereo, `Vio`
  stereo+IMU, and `OrbSlam` stereo+IMU with loop closing.
- Literature only: upstream `STATUS.md` Basalt table, ORB-SLAM3 EuRoC results.
- Optional host-only: run ORB-SLAM3 or OpenVINS in Docker on Linux; do not port
  them to QNX in this window.

## 9. Risks and fallbacks

| Risk | Impact | Fallback |
|---|---|---|
| QNX std build fails | blocks all QNX work | try Ferrocene QNX SDK if available; otherwise QNX rustc 1.85 + older kornia-rs subset |
| Dependency needs QNX patch | build failure | add `cfg(target_os = "qnx")`, fork in `patches/`, document |
| QEMU too slow | demo misses deadlines | lower resolution, fewer frames, mono only; report honestly |
| Windows MSVC build fails | no Windows row | use the Linux row and label Windows as unavailable |
| Time overrun | incomplete submission | freeze features on Dec 14; ship mono QNX demo + accuracy table |

## 10. Definition of done

- Public repo with Apache-2.0 visible in About.
- QNX build and run instructions with version, target, toolchain.
- A QNX binary that runs in QEMU and writes a trajectory.
- `PORTING.md` listing every patch and file changed.
- Benchmark table: ATE/RPE and latency for at least QNX + Linux.
- Demo video < 3 minutes on YouTube.
- Upstream URL and PR URL (if opened) in the README and Devpost form.
- No unverified claims: every number traceable to a command and a run directory.

## 11. Open questions

- Collaborator GitHub username for repo access?
- Windows host: MSVC toolchain installed, and which drive/path for the repo?
- Exact QNX SDP version installed (8.0.5 or 8.0.6)?
- Do we have a Raspberry Pi 5 for a real-hardware row? If yes, add it.
