# Rejected feature comparison: stale executable

This attempt is retained for transparency. The executable labelled buffered-bd97461 was a stale upstream binary from a shared Cargo target directory. Its SHA-256 matches the unchanged upstream executable. The serial telemetry-enabled pass completed, but the next invocation rejected `--prefetch` before processing frames. This directory is **not feature-branch performance evidence** and is excluded from feature comparisons.

Source fields in environment.json reflect the intended build, not the actual binary. The binary SHA-256 identifies the error. The completed serial run is usable only as an additional upstream telemetry measurement. The failed prefetch attempt has no trajectory or timing CSV.

The rebuilt binary and capability-checked comparison are retained in `../ac-qemu72-feature-verified-full/`. The harness now records executable help and validates requested pipeline options before running a sequence.
