#!/usr/bin/env bash
# Unit and integration checks for the telemetry path.
set -euo pipefail

cd "$(dirname "$0")/.."

cargo test -p qnx-slam
cargo build --release -p qnx-slam
.venv/bin/python -m unittest tools.test_rerun_bridge

if [ -d data/euroc/V1_01_easy-demo ]; then
  ./target/release/qnx-slam \
    --data data/euroc/V1_01_easy-demo \
    --max-frames 10 \
    --rate 0 \
    --telemetry \
    --telemetry-keypoints \
    2>/tmp/qnx-slam-telemetry-summary.txt \
    | .venv/bin/python tools/rerun_bridge.py --dry-run --no-images
  echo "runner summary: $(cat /tmp/qnx-slam-telemetry-summary.txt)"
else
  echo "dataset not present; skipped the telemetry pipe check"
fi
