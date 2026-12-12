# Unchanged upstream reproduction on the laptop

## Result

All three full-sequence runs completed with 2,912 ordered timing rows, no
decode/processing errors and no dropped frames. **Every run missed all 2,912
scheduled 50 ms deadlines.** Matching the runner and compute configuration did
not reproduce the maintainer's 12–17 warm-cache misses on this laptop.

| Run | Cache label | Missed | p50 work | p95 work | p99 work | p50 estimator | Poses | ATE SE(3) |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 01 | First after guest reboot | 2912 / 2912 | 234.2 ms | 420.8 ms | 592.5 ms | 129.0 ms | 2749 | 1.4983 m |
| 02 | Warm repeat | 2912 / 2912 | 293.4 ms | 477.3 ms | 619.7 ms | 171.6 ms | 2691 | 1.5345 m |
| 03 | Warm repeat | 2912 / 2912 | 139.0 ms | 249.1 ms | 349.4 ms | 85.0 ms | 2802 | 1.3075 m |

Median decode/grayscale time was approximately 56.0 / 63.9 / 29.1 ms in runs
01/02/03. Both preparation and estimator time were substantially higher than
the upstream maintainer's recorded values. These components should be profiled
before assigning the gap to one cause.

Run 01's trajectory is **byte-identical** to the maintainer's committed
`bench/runs/native-20/qnx/traj.txt` and `qnx-repeat-cold/traj.txt` at upstream
489168a (Git blob `4899c4852bdae3e7f4862aa14976549a8b55f859`). It also reproduces
the reported ATE/RPE values. Runs 02 and 03 differ, consistent with this
estimator's asynchronous mapping, but causal attribution was not isolated.
Accuracy was evaluated separately after all timing runs with the unchanged
upstream evaluation script, evo 1.38.1 and NumPy 2.5.5.

## What matched

- Unmodified `git archive` of upstream
  `489168a4e40d8cbacad5207bc77cbe5e42dfd14f`; no buffered-pipeline changes.
- Pinned nightly 2026-11-09, release build, QNX `x86_64-pc-qnx`, built standard
  library, qcc/GCC 12.2.0. See `build-configuration.json` for source hashes.
- Same full EuRoC V1_01_easy cam0 sequence, all 2,912 frames, unchanged PNGs,
  source timestamp pacing, half resolution and 400 keypoints.
- KVM, `-cpu host`, four guest vCPUs, 2 GB RAM, process affinity to host CPUs
  4–11, IDE disk, QNX 8.0.0 image build 2026-10-30.
- Root execution, `--sched-fifo --priority 10 --mlockall`, no telemetry or
  injected faults. Each run acknowledged FIFO and successful memory locking.
- A retained `pidin` snapshot from run 01 shows the main thread and five
  workers at `10f`. One snapshot does not establish every thread's policy for
  the whole run or a worst-case scheduling bound.
- Guest reboot before run 01, then two full sequential repeats without reboot.
  Host filesystem caches were not cleared, matching the documented
  "first after boot" definition rather than claiming wholly cold storage.

## Remaining differences and confounders

- This is QNX inside KVM inside **WSL2/Windows**, on an AMD Ryzen 7 7735HS.
  It is not the maintainer's host environment or physical hardware.
- Installed QEMU is **8.2.2**, versus the maintainer's **7.2.22**.
- Host power profile was Balanced. Windows was observed on battery during
  runs 01 and 02 (43%, then 37%, then 28% charge). One first-run sample reported
  44% processor performance. Power/frequency/temperature were not continuously
  controlled or recorded; do not attribute a specific amount of slowdown to
  battery operation. A later observation taken after resuming the chat shows
  51% charge and is **not** evidence of the power state throughout run 03.
- Host free physical RAM was low at the recorded snapshot. Ordinary host
  background activity was not isolated. No builds/downloads or intentional
  CPU-hog test ran during the three timing passes.
- The guest data partition is **1280 MiB**, not the maintainer's 4096 MiB,
  to fit host storage; 20,000 inodes were reserved and the full dataset fit.
- These are three diagnostic runs under changing, incompletely controlled host
  conditions. Cache effects, hardware, power management, emulator differences,
  storage and nested virtualization have not been separated experimentally.

The result establishes that the poor timing is reproducible with **unchanged
upstream code** here; it cannot be blamed solely on the buffered feature branch.
It neither disproves the maintainer's measured results nor establishes the
root cause of the gap. A useful next comparison requires controlled AC power
and a more closely matched hypervisor/emulator environment.

## Evidence and reproduction

Each `0*-serial/` directory retains the exact command, raw CSV, trajectory,
stdout/stderr and independently evaluated accuracy JSON. `verified-comparison.json`
contains integrity hashes and checked counters; `summary.json` is the initial
runner summary. `environment.json`, `host-configuration.json`,
`build-configuration.json` and the power observations disclose the setup.

After building the unchanged source and deploying the dataset to an existing
localhost guest, reboot the guest, then run the host-side harness:

```bash
python3 scripts/compare-pipeline.py \
  --binary "$HOME/qnx-work/bin/qnx-slam-upstream-489168a" \
  --data "$HOME/qnx-work/upstream-input" \
  --ssh-key "$HOME/qnx-work/ssh/id_ed25519" \
  --remote-data /data/euroc/V1_01_easy \
  --source-commit 489168a4e40d8cbacad5207bc77cbe5e42dfd14f \
  --output bench/runs/upstream-matched-laptop-new \
  --frames 2912 --repeat 3 --modes serial --mlockall --first-after-guest-reboot
```

Here `upstream-input` contains only the camera CSV, sensor calibration, input
manifest and ground truth. Images were streamed directly from the public ZIP
mirror into the guest, without a second 1 GiB image copy on the host. The
recorded original image manifest is retained alongside the input CSV hashes.

## Cleanup

The disposable Windows Cargo Git download cache from earlier failed Windows
builds was removed. The completed QNX Software Center process was closed to
release about 1.1 GiB of RAM. No SDK/license, installed Rust toolchain, project
source or existing benchmark evidence was removed. The benchmark VM was stopped
after all runs, and temporary system-sleep prevention was released. The full
guest dataset and results remain available for a controlled-power rerun.
