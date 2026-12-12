# Buffered SLAM validation handoff

Branch: `feature/buffered-slam-pipeline`, based on upstream `489168a`.

The change adds opt-in ordered image prefetch (`--prefetch 4`) and asynchronous evidence/telemetry (`--async-output`). Defaults remain serial. Estimator state remains sequential; visualization can drop bounded batches, while essential evidence must drain successfully. See [pipeline design](buffered-pipeline.md) for timing boundaries, startup cost and limits. This is offline read-ahead; future live-camera frames cannot be prepared ahead of capture.

## Build and verify

Use the repository's pinned Rust nightly and QNX SDP 8 environment. Use a separate target directory for this checkout: sharing one with the unchanged upstream snapshot previously supplied a stale binary despite a successful cached Cargo build.

```bash
source ~/qnx800/qnxsdp-env.sh
export CARGO_TARGET_DIR="$HOME/qnx-work/target-buffered-validation"
cargo test --locked --release -p qnx-slam -j2
cargo build --locked --release -p qnx-slam --target x86_64-pc-qnx -Zbuild-std=std,panic_abort -j2
```

The comparison harness deploys to an existing localhost QNX guest and verifies the executable help exposes every requested pipeline option before timing. Adjust paths and SSH port for your setup. Supply the full EuRoC V1_01_easy camera input both locally and in the guest; local metadata-only input is supported if images are already deployed.

```bash
python3 scripts/compare-pipeline.py \
  --binary "$CARGO_TARGET_DIR/x86_64-pc-qnx/release/qnx-slam" \
  --data /path/to/V1_01_easy \
  --ssh-key /path/to/guest_key --port 2222 \
  --remote-data /data/euroc/V1_01_easy \
  --source-commit "$(git rev-parse HEAD)" \
  --output bench/runs/teammate-buffered-new \
  --frames 2912 --repeat 3 --modes serial,prefetch,output,buffered \
  --mlockall --telemetry --timeout 1800
```

Keep AC power, VM allocation, FIFO policy, telemetry settings and input fixed. Alternate rounds reverse mode order. Run no builds or accuracy evaluation concurrently. Evaluate every trajectory with `bench/evaluate.py`; retain coverage and error as well as timing. Test telemetry against a slow reader separately before making backpressure claims. Windows hosts may optionally enforce sampled AC power using the monitor and `--power-log` described in the pipeline guide.

## Current evidence and limits

Earlier short Linux/QNX comparisons and failure-path tests are retained under `bench/runs/pipeline-*`. Eleven Rust unit tests passed during implementation. Those short runs did not establish near-zero misses.

The new full AC/QEMU 7.2.22 **unchanged upstream** runs completed with 2,836 and 2,816 misses out of 2,912 frames (median work 81.1 and 88.3 ms). Each acknowledged memory locking and FIFO 10. Power samples remained online. Accuracy and raw CSV/trajectories are under `bench/runs/ac-qemu72-upstream-full/`. KVM still runs inside WSL2/Windows, so this is not an exact reproduction of a direct Linux host. AC and emulator changed together; their effects cannot be separated.

`ac-qemu72-feature-full` is a rejected stale-binary attempt, explicitly labelled. `ac-qemu72-feature-verified-full` verified the rebuilt feature binary but was interrupted at the user's request to hand testing to their teammate. Neither establishes full-sequence feature performance. Large compressed telemetry streams stay local and are excluded from Git; committed indexes record their hashes, counts and truncation status.

Please check all modes finish without errors or dropped input, essential CSV rows match input timestamp order, poses retain useful accuracy/coverage, and prefetch startup/input-underrun and telemetry-drop/shutdown counters are reported. Near-zero misses remains a goal, not an achieved result.
