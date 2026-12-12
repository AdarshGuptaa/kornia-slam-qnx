# Interrupted feature comparison

The executable was rebuilt from feature source 2070c49 and its QNX help output verified the prefetch and async-output options. The user requested stopping local benchmarking and pushing the branch for testing on their teammate's machine. The VM was stopped during the first serial pass; no completed feature performance result is claimed here. Partial captured telemetry/stderr are diagnostic only. Missing CSV/trajectory files reflect interruption before collection, not a completed correctness test.

Use the reproduction instructions in docs/buffered-pipeline.md to run a fresh comparison on the intended host. Keep telemetry, input, CPU count, scheduling, memory locking and power settings identical across modes.
