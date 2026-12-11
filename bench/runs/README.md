# Raw benchmark runs

These are the artifacts behind `bench/results.csv` and `docs/results.md`.
They are intentionally small: 300–2912-frame trajectories, per-frame latency
CSVs, and the stress meta/run logs.

| Directory | What it is |
|---|---|
| `native-20/linux/` | Full `V1_01_easy`, native 20 Hz, Linux |
| `native-20/qnx/` | Full `V1_01_easy`, native 20 Hz, QNX + mlockall |
| `qnx-stress/fifo1-verified/` | 300 frames, 4 hog threads, `SCHED_FIFO` 20 |
| `qnx-stress/fifo0-verified/` | Same load, no `SCHED_FIFO` |
| `qnx-stress/drop-late-30/` | Fixed 30 Hz with `--drop-late` |
| `fault/` | Drop, blank, and delay latency CSVs |

Each stress directory contains:

- `latency.csv` — frame, scheduled offset, decode, estimator, work, lateness,
  status
- `traj.txt` — TUM trajectory
- `meta.txt` — FIFO, priority, hog threads, frames, exit code
- `run.txt` — the runner summary and SSH output

The full-sequence native files use the older `total_ms` header, which is the
same value now called `work_ms`: time after the scheduled point, excluding
schedule backlog. `lateness_ms` is the end-to-end schedule metric.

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
