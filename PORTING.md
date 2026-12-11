# Porting log

Chronological record of the QNX port: what changed, why, and what is still
unverified. `PORTINGPLAN.md` is the forward-looking plan; this file is the
evidence trail.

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

- Host `cargo build` result: _pending in this log entry; see next section._
- QNX build: pending SDP installation.
- QNX runtime: pending.

### Known gaps

- The `qnx-slam` runner currently supports monocular EuRoC only.
- Stereo and IMU configs will be added after the monocular path runs on QNX.
- `bench/` has the protocol; the scripts and result tables land after the first
  three-platform run.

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
