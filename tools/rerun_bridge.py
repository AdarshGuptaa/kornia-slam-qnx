#!/usr/bin/env python3
"""Draw kornia-slam QNX telemetry in Rerun on the host.

The QNX runner prints newline-delimited JSON on stdout. This bridge reads that
stream, loads the matching EuRoC frame from the host dataset, and logs the
camera, trajectory, keypoints, map points, and per-frame timing to Rerun.

The QNX target has no display and no Rerun dependency. SSH (or any pipe) is the
telemetry link; this script is the operator station.
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from collections import Counter
from pathlib import Path

import numpy as np


def load_frame_paths(data_dir: Path) -> list[Path]:
    """Map cam0 frame index to its PNG, in data.csv order."""
    cam = data_dir / "mav0" / "cam0"
    csv_path = cam / "data.csv"
    if not csv_path.exists():
        raise SystemExit(f"rerun_bridge: no {csv_path}")

    paths: list[Path] = []
    with csv_path.open(errors="replace") as handle:
        for line in handle:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            _, name = line.split(",", 1)
            paths.append(cam / "data" / name.strip())
    return paths


def normalize_quat(q) -> list[float]:
    """Unit quaternion in xyzw order."""
    x, y, z, w = (float(v) for v in q)
    norm = math.sqrt(x * x + y * y + z * z + w * w)
    if norm == 0.0:
        return [0.0, 0.0, 0.0, 1.0]
    return [x / norm, y / norm, z / norm, w / norm]


class Bridge:
    """Translate telemetry events into Rerun logs, or count them in dry-run."""

    def __init__(
        self,
        data_dir: Path | None = None,
        *,
        dry_run: bool = False,
        no_images: bool = False,
        no_spawn: bool = False,
        max_points: int = 5000,
    ) -> None:
        self.dry_run = dry_run
        self.no_images = no_images
        self.max_points = max_points
        self.counts: Counter[str] = Counter()
        self.trajectory: list[list[float]] = []
        self.rig: dict | None = None
        self.frame_paths: list[Path] = []
        self.image_errors = 0

        if data_dir is not None and not no_images:
            self.frame_paths = load_frame_paths(data_dir)

        if dry_run:
            self.rr = None
        else:
            import rerun as rr

            rr.init("kornia-slam-qnx", spawn=not no_spawn)
            self.rr = rr

    def handle(self, event: dict) -> None:
        kind = event.get("t")
        if kind is None:
            return
        self.counts[kind] += 1
        if self.dry_run:
            return

        rr = self.rr
        if kind == "rig":
            self.rig = event
            rr.log(
                "world/camera/pinhole",
                rr.Pinhole(
                    focal_length=[float(event["fx"]), float(event["fy"])],
                    principal_point=[float(event["cx"]), float(event["cy"])],
                    resolution=[int(event["width"]), int(event["height"])],
                    image_plane_distance=0.1,
                ),
            )
        elif kind == "frame":
            self._frame(event)
        elif kind == "keypoints":
            xy = np.asarray(event.get("xy", []), dtype=np.float32)
            if xy.size:
                rr.log("image/keypoints", rr.Points2D(xy, radii=1.5))
        elif kind == "map":
            pts = np.asarray(event.get("pts", [])[: self.max_points], dtype=np.float32)
            if pts.size:
                rr.log("world/map_points", rr.Points3D(pts, radii=0.01))
        elif kind == "summary":
            rr.log("summary", rr.TextLog(json.dumps(event)))
            print(f"summary: {json.dumps(event)}", file=sys.stderr)

    def _frame(self, event: dict) -> None:
        rr = self.rr
        idx = int(event["i"])
        rr.set_time("frame", sequence=idx)

        p = [float(v) for v in event["p"]]
        q = normalize_quat(event["q"])
        rr.log(
            "world/camera",
            rr.Transform3D(translation=p, rotation=rr.Quaternion(xyzw=q)),
        )

        self.trajectory.append(p)
        rr.log(
            "world/trajectory",
            rr.LineStrips3D([np.asarray(self.trajectory, dtype=np.float32)]),
        )
        rr.log("timing/process_ms", rr.Scalars(float(event["ms"])))
        work = event.get("work_ms", event.get("total_ms"))
        if work is not None:
            rr.log("timing/work_ms", rr.Scalars(float(work)))
        if "lateness_ms" in event:
            rr.log("timing/lateness_ms", rr.Scalars(float(event["lateness_ms"])))
        rr.log("status", rr.TextLog(str(event.get("status", ""))))

        if self.frame_paths and 0 <= idx < len(self.frame_paths):
            try:
                from PIL import Image

                image = np.asarray(Image.open(self.frame_paths[idx]).convert("L"))
                rr.log("image", rr.Image(image))
            except Exception as error:  # a missing frame must not kill the bridge
                self.image_errors += 1
                if self.image_errors <= 3:
                    print(f"image {idx}: {error}", file=sys.stderr)

    def finish(self) -> None:
        print(
            "telemetry: "
            + " ".join(f"{k}={v}" for k, v in sorted(self.counts.items()))
            + f" images_failed={self.image_errors}",
            file=sys.stderr,
        )


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--data",
        type=Path,
        default=Path("data/euroc/V1_01_easy-demo"),
        help="EuRoC sequence directory used by the QNX run",
    )
    parser.add_argument("--dry-run", action="store_true", help="parse only; no Rerun")
    parser.add_argument("--no-images", action="store_true", help="do not load PNGs")
    parser.add_argument("--no-spawn", action="store_true", help="do not spawn the viewer")
    parser.add_argument("--max-points", type=int, default=5000)
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    bridge = Bridge(
        args.data,
        dry_run=args.dry_run,
        no_images=args.no_images,
        no_spawn=args.no_spawn,
        max_points=args.max_points,
    )
    for line in sys.stdin:
        line = line.strip()
        if not line or not line.startswith("{"):
            continue
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            continue
        bridge.handle(event)
    bridge.finish()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
