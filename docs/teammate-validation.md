# Prefetch validation handoff

Branch: `prefetch-only`, extracted from the `feature/buffered-slam-pipeline`
prototype. It adds opt-in ordered image prefetch (`--prefetch 4`) and leaves
sequential preparation as the default. Async evidence/telemetry output is not
part of this branch.

See [prefetch design](buffered-pipeline.md) for timing boundaries, startup cost
and limits. This is offline read-ahead; future live-camera frames cannot be
prepared ahead of capture.

## Build and verify

Use the repository's pinned Rust nightly and QNX SDP 8 environment. Use a
separate target directory for this checkout.

```bash
source ~/qnx800/qnxsdp-env.sh
export CARGO_TARGET_DIR="$HOME/qnx-work/target-prefetch-validation"
cargo test --locked --release -p qnx-slam -j2
cargo build --locked --release -p qnx-slam --target x86_64-pc-qnx -Zbuild-std=std,panic_abort -j2
```

The comparison harness deploys to an existing localhost QNX guest and verifies
that the executable exposes the requested options before timing.

```bash
python3 scripts/compare-pipeline.py \
  --binary "$CARGO_TARGET_DIR/x86_64-pc-qnx/release/qnx-slam" \
  --data /path/to/V1_01_easy \
  --ssh-key /path/to/guest_key --port 2222 \
  --remote-data /data/euroc/V1_01_easy \
  --source-commit "$(git rev-parse HEAD)" \
  --output bench/runs/prefetch-validation \
  --frames 2912 --repeat 2 --modes serial,prefetch \
  --mlockall --timeout 1800
```

Keep AC power, VM allocation, FIFO policy and input fixed. Alternate rounds
reverse mode order. Run no builds or accuracy evaluation concurrently.
Evaluate every trajectory with `bench/evaluate.py`; retain coverage and error
as well as timing.

## Current evidence and limits

The 300-frame QNX crosscheck on 4 vCPU / 2 GB found:

| Mode | Missed / 300 | Underruns |
| --- | ---: | ---: |
| serial | 19–192 | 0 |
| prefetch | 0–6 | 0–6 |

That looked promising, so the full 2,912-frame sequence was run twice on the
same 4-vCPU / 2-GB QNX guest with `mlockall`:

| Round | Mode | Missed / 2912 | p50 work | p99 work | p50 process |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | prefetch | 90 | 28.6 ms | 53.0 ms | 28.6 ms |
| 1 | serial | 504 | 32.2 ms | 96.1 ms | 24.0 ms |
| 2 | serial | 57 | 31.0 ms | 52.6 ms | 24.5 ms |
| 2 | prefetch | 77 | 28.1 ms | 52.8 ms | 28.1 ms |

Prefetch lowers the main-thread work median by about 3 ms, but it raises the
estimator median by about 4 ms: the preparation worker inherits FIFO 10 and
competes with the sequential estimator on four vCPUs. The full-sequence miss
count does not improve consistently.

This branch is therefore **not merged as a performance win**. It needs a
lower-priority preparation worker or spare CPU capacity, followed by another
full-sequence comparison. Near-zero misses remains a goal, not an achieved
result.

Prefetch workers inherit scheduling; distinct worker priority and CPU affinity
have not been designed or validated. Inline evidence and telemetry still run on
the main thread.
