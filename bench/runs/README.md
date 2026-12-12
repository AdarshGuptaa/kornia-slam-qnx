# Raw benchmark runs

These are the retained artifacts behind the native-20, Linux-VM, stress-pair,
and drop-late rows of `bench/results.csv`. The fixed-rate bare-metal
full-sequence and 300-frame baseline/telemetry rows were measured but their raw
files are not retained here. Files are small: per-frame latency CSVs, TUM
trajectories where kept, and stress meta/run logs.

| Directory | What it is |
|---|---|
| `native-20/linux/` | Full `V1_01_easy`, native 20 Hz, Linux |
| `native-20/qnx/` | Full `V1_01_easy`, native 20 Hz, QNX + mlockall (warm) |
| `native-20/qnx-repeat-cold/` | Same run, first pass after boot (cold cache) |
| `native-20/qnx-repeat-warm/` | Same run, third pass (warm cache) |
| `linux-vm/` | Identical 4-vCPU / 2 GB QEMU guest: native 20 Hz FIFO/CFS, fixed 25/30 Hz, hog pair |
| `qnx-stress/fifo1-mlockall/` | 300 frames, 4 hog threads, `SCHED_FIFO` 20, mlockall |
| `qnx-stress/fifo0-mlockall/` | Same load, no `SCHED_FIFO`, mlockall |
| `qnx-stress/drop-late-30/` | Fixed 30 Hz with `--drop-late` |
| `fault/` | Drop, blank, and delay latency CSVs |

The two `fifo*-mlockall` directories contain:

- `latency.csv` — frame, scheduled offset, decode, estimator, work, lateness,
  status
- `traj.txt` — TUM trajectory
- `meta.txt` — FIFO, priority, hog threads, frames, exit code
- `pidin.txt` — hog processes and priorities (new runs)
- `run.txt` — the runner summary and SSH output

The `drop-late-30` directory has the same files except `pidin.txt` and the hog
fields; its `meta.txt` records the drop-late flags and counts.

The full-sequence native and 300-frame fault CSVs use the older `total_ms`
header, which is the same value now called `work_ms`: time after the scheduled
point, excluding schedule backlog. `lateness_ms` is the end-to-end schedule
metric.

Reproduce:

```bash
# native full
QNX_HOST_IP=127.0.0.1 QNX_PORT=2222 scripts/qnx-run.sh \
  target/x86_64-pc-qnx/release/qnx-slam \
  --data /data/euroc/V1_01_easy --max-frames 0 --pace timestamps \
  --scale 0.5 --keypoints 400 --sched-fifo --priority 10 --mlockall \
  --trajectory-out /data/traj.txt --latency-out /data/latency.csv

# stress pair
FIFO=1 PRIORITY=20 HOG_THREADS=4 FRAMES=300 scripts/qnx-stress.sh
FIFO=0 HOG_THREADS=4 FRAMES=300 scripts/qnx-stress.sh
```
