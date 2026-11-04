#!/usr/bin/env bash
# Host side of a recovery build: copy the device tree into the source tree and start
# the Docker build in the background.
# Usage: scripts/run-build.sh [nocrypt]
#   nocrypt  diagnostic build without decryption (ZEPHYR_NOCRYPT=1)
# Output: /data/zephyr-build/work/fox_14.1/out/target/product/zephyr/OrangeFox-*.img
set -euo pipefail

HERE=$(cd "$(dirname "$0")/.." && pwd)
W=/data/zephyr-build/work

case "${1:-}" in
  "")      script=build.sh ;;
  nocrypt) script=build-nocrypt.sh ;;
  *)       echo "usage: $0 [nocrypt]" >&2; exit 1 ;;
esac

if docker ps --format '{{.Names}}' | grep -qx fox-build; then
  echo "fox-build is already running; follow it with: tail -f $W/build.log" >&2
  exit 1
fi
docker rm fox-build >/dev/null 2>&1 || true

# --exclude .git: the device tree is its own git repo; keep that out of the source tree.
rsync -a --delete --exclude .git "$HERE/device_xiaomi_zephyr/" "$W/fox_14.1/device/xiaomi/zephyr/"

# Keep the previous log; otherwise a quick look can read the old result.
[ -f "$W/build.log" ] && mv "$W/build.log" "$W/build-$(date +%Y%m%d-%H%M%S).log"

docker run -d --name fox-build \
  -v "$W:/work" \
  -v "$HERE/scripts/$script:/build.sh:ro" \
  fox-builder:22.04 bash -lc '/build.sh > /work/build.log 2>&1'

echo "Build started ($script). Follow it with: tail -f $W/build.log"
