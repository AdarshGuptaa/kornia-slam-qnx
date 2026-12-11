"""Tests for the host-side Rerun telemetry bridge."""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from tools import rerun_bridge as rb


class BridgeTests(unittest.TestCase):
    def test_normalize_quat(self) -> None:
        self.assertEqual(rb.normalize_quat([0, 0, 0, 2]), [0.0, 0.0, 0.0, 1.0])
        self.assertEqual(rb.normalize_quat([0, 0, 0, 0]), [0.0, 0.0, 0.0, 1.0])

    def test_load_frame_paths_strips_crlf_and_comments(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cam = Path(tmp) / "mav0" / "cam0"
            (cam / "data").mkdir(parents=True)
            (cam / "data.csv").write_text(
                "#timestamp,filename\r\n1,a.png\r\n2,b.png\r\n", encoding="utf-8"
            )
            paths = rb.load_frame_paths(Path(tmp))
            self.assertEqual([p.name for p in paths], ["a.png", "b.png"])

    def test_dry_run_counts_events(self) -> None:
        bridge = rb.Bridge(None, dry_run=True, no_images=True)
        events = [
            {"t": "rig", "fx": 1, "fy": 1, "cx": 0, "cy": 0, "width": 2, "height": 2},
            {
                "t": "frame",
                "i": 0,
                "ts": 1,
                "p": [0, 0, 0],
                "q": [0, 0, 0, 1],
                "ms": 1.0,
                "status": "Tracked",
                "kf": 0,
            },
            {"t": "keypoints", "i": 0, "xy": [[1.0, 2.0]]},
            {"t": "map", "i": 0, "pts": [[1.0, 2.0, 3.0]]},
            {"t": "summary", "frames": 1, "errors": 0, "decode_errors": 0,
             "missed": 0, "proc_misses": 0, "sensor_hz": 20,
             "p50_work": 1, "p95_work": 1, "p99_work": 1, "max_work": 1,
             "p50_late": 1, "p95_late": 1, "p99_late": 1, "max_late": 1},
        ]
        for event in events:
            bridge.handle(event)
        self.assertEqual(bridge.counts["frame"], 1)
        self.assertEqual(bridge.counts["keypoints"], 1)
        self.assertEqual(bridge.counts["map"], 1)

    def test_cli_dry_run(self) -> None:
        sample = "\n".join(
            [
                json.dumps({"t": "rig", "fx": 1, "fy": 1, "cx": 0, "cy": 0,
                            "width": 2, "height": 2}),
                json.dumps({"t": "frame", "i": 0, "ts": 1, "p": [0, 0, 0],
                            "q": [0, 0, 0, 1], "ms": 1.0, "status": "Tracked",
                            "kf": 0}),
                json.dumps({"t": "summary", "frames": 1, "errors": 0,
                            "decode_errors": 0, "missed": 0, "proc_misses": 0,
                            "sensor_hz": 20, "p50_work": 1, "p95_work": 1,
                            "p99_work": 1, "max_work": 1, "p50_late": 1,
                            "p95_late": 1, "p99_late": 1, "max_late": 1}),
            ]
        )
        result = subprocess.run(
            [sys.executable, str(Path(rb.__file__)), "--dry-run", "--no-images"],
            input=sample,
            text=True,
            capture_output=True,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("frame=1", result.stderr)


if __name__ == "__main__":
    unittest.main()
