#!/usr/bin/env bash
# Fetch one EuRoC MAV sequence into data/euroc/<name>/.
# Usage: scripts/fetch-demo-data.sh [MH_01_easy]
set -euo pipefail

sequence=${1:-MH_01_easy}
case "$sequence" in
  MH_01_easy | MH_02_easy | MH_03_medium | MH_04_difficult | MH_05_difficult)
    folder=machine_hall
    ;;
  V1_01_easy | V1_02_medium | V1_03_difficult | V2_01_easy | V2_02_medium | V2_03_difficult)
    folder=vicon_room
    ;;
  *)
    echo "unknown EuRoC sequence: $sequence" >&2
    exit 2
    ;;
esac

# The ETH host is the canonical source. V1_01_easy has a public Hugging Face
# mirror, which is useful when robotics.ethz.ch is slow or unreachable.
url="${EUROC_URL:-}"
if [ -z "$url" ]; then
  case "$sequence" in
    V1_01_easy)
      url="https://huggingface.co/datasets/pepijn223/euroc-mirror/resolve/main/V1_01_easy.zip"
      ;;
    *)
      url="http://robotics.ethz.ch/~asl-datasets/ijrr_euroc_mav_dataset/${folder}/${sequence}/${sequence}.zip"
      ;;
  esac
fi

dest="data/euroc"
mkdir -p "$dest"

if [ -d "$dest/$sequence/mav0/cam0" ]; then
  echo "already present: $dest/$sequence"
  exit 0
fi

command -v unzip >/dev/null || {
  echo "unzip is required: sudo apt install unzip" >&2
  exit 1
}

zip="${TMPDIR:-/tmp}/${sequence}.zip"
echo "downloading $url"
curl -L --fail --retry 3 --progress-bar -o "$zip" "$url"

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT
unzip -q "$zip" -d "$tmpdir"
rm -f "$zip"

# ASL zips usually contain <sequence>/mav0. Some mirrors drop the mav0 level,
# leaving cam0/imu0/... at the sequence root; normalise both layouts.
root="$tmpdir/$sequence"
[ -d "$root" ] || root="$tmpdir"
if [ ! -d "$root/mav0" ] && [ -d "$root/cam0" ]; then
  mkdir -p "$root/mav0"
  for component in cam0 cam1 imu0 state_groundtruth_estimate0 vicon0 pointcloud0; do
    if [ -e "$root/$component" ]; then
      mv "$root/$component" "$root/mav0/"
    fi
  done
fi
if [ ! -d "$root/mav0/cam0" ]; then
  echo "unexpected dataset layout: no mav0/cam0 under $root" >&2
  exit 1
fi

mkdir -p "$dest/$sequence"
mv "$root/mav0" "$dest/$sequence/"
rm -rf "$dest/__MACOSX" "$dest/$sequence/__MACOSX"
echo "dataset ready: $dest/$sequence"
