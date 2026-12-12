# Prefetch recorded-image replay

This change starts from upstream `489168a`. It keeps the estimator and its
dependency patches unchanged and adds one opt-in runner feature:

```bash
# Sequential preparation (default comparison mode)
qnx-slam --data /data/euroc/V1_01_easy --pace timestamps --scale 0.5 --keypoints 400

# Prepare up to four images ahead
qnx-slam --data /data/euroc/V1_01_easy --pace timestamps --scale 0.5 --keypoints 400 \
  --prefetch 4
```

Async evidence and telemetry delivery are **not** part of this change. The
earlier PR prototype included them; the measured combined mode was unstable and
is not merged.

## Ownership and bounds

```text
PNG files -> preparation worker -> bounded prepared-image queue
                                            |
                               one sequential SlamSystem owner
                                            |
                         trajectory + latency CSV + telemetry
```

- `--prefetch 0` prepares in the main loop. A positive value (maximum 64)
  starts one preparation worker, with ordered results and decode errors.
  The same preparation function performs grayscale conversion, resizing and
  `Image` construction in both modes. Each queued item has its frame index;
  dropped frames are discarded without changing later image/timestamp pairing.
- The queue holds at most N prepared items. There can additionally be one image
  being prepared by the producer and one owned by SLAM. The frame/path list is
  loaded separately, as in upstream. Four half-resolution grayscale pixel
  buffers use about 0.35 MiB, excluding these additional images and allocations.
- Before the replay clock starts, startup waits for the queue to fill, or for
  all items in a shorter clip. `startup_preparation_ms` reports this cost.
  Startup is not free and the queue is not guaranteed to remain full.
- An empty queue at demand records `input_underrun=true`. Actual blocked time
  is `input_wait_ms` and remains inside the frame's scheduled latency.

## Timing contract

Prefetch measures the same **pose-ready** boundary as the serial mode: after the
SLAM call and conversion to a pose record, before evidence serialization and
telemetry export. This is local result readiness, not controller receipt or
completion of physical movement.

The first eight CSV columns retain their names and order; three are appended:

| Column | Meaning |
| --- | --- |
| `decode_ms` | File loading, PNG decoding and grayscale conversion, measured wherever preparation ran |
| `preparation_ms` | Entire preparation including resize and SLAM image construction |
| `process_ms` | The `process_image` call |
| `work_ms` | From actual frame start to pose readiness; includes synchronous preparation or input waiting |
| `lateness_ms` | From scheduled source release to pose readiness; includes backlog |
| `input_wait_ms` | Time waiting on the prepared-input queue |
| `input_underrun` | At least one demanded input item was not ready |

`preparation_ms` is not added to `work_ms` in prefetch mode: the stages overlap.
Pose/CSV serialization is not included in current-frame readiness; inline
output can still postpone the next frame. Errors fail the run and are retained
in the CSV; dropped and `Skipped` frames are not evidence of fresh tracked poses.

This is **offline read-ahead**, not a live-camera latency claim. Recorded future
images exist before release. A camera cannot supply future images, so a live
pipeline must start its latency clock at capture and include preparation.

## Reproducible comparison

Build with the pinned nightly and SDK as documented in the main README. Run
tests with `cargo test --locked --release -p qnx-slam -j 2`. The comparison script
uses only Python's standard library and preserves every raw CSV, trajectory,
stdout, stderr, executable hash, command and input-timestamp identity.

```bash
python3 scripts/compare-pipeline.py \
  --binary "$HOME/qnx-work/target/release/qnx-slam" \
  --data "$HOME/qnx-work/data/euroc/V1_01_easy" \
  --source-commit "$(git rev-parse HEAD)" \
  --output bench/runs/pipeline-host --repeat 2

# Existing localhost QNX VM; the same clip must already be deployed there.
python3 scripts/compare-pipeline.py \
  --binary "$HOME/qnx-work/target/x86_64-pc-qnx/release/qnx-slam" \
  --data "$HOME/qnx-work/data/euroc/V1_01_easy" \
  --ssh-key "$HOME/.ssh/id_ed25519" --remote-data /data/euroc/V1_01_easy \
  --source-commit "$(git rev-parse HEAD)" \
  --output bench/runs/pipeline-qnx --repeat 2 \
  --mlockall
```

The script uses two modes: serial and prefetch. Alternate rounds reverse order.
These are uncontrolled-cache runs, not proof of cold-cache performance. Do not
build other software during measurements. QNX runs request FIFO 10; host runs
use the host default. `--mlockall` requests memory locking. `--power-log`
accepts the live JSONL produced by `scripts/watch-benchmark-power.ps1` and
requires fresh AC samples before and throughout each timed run. Label these
settings when comparing results.

Retain trajectory accuracy/tracking coverage along with miss counts. Exact
trajectory equality is informative on a short clip but is not guaranteed by
asynchronous SLAM mapping across longer runs.

## Remaining limits

Workers inherit scheduling policy; this change does not yet assign a distinct
worker priority or CPU affinity, or prove bounds on estimator/map-lock time.
The upstream atomic-wait spin fallback remains unchanged. An empty queue makes
the main thread wait; prefetch only helps when preparation would otherwise sit
on the deadline path. Inline evidence and telemetry still run on the main
thread. Near-zero misses is a target, not a result promised by this change.
