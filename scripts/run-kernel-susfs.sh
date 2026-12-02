#!/usr/bin/env bash
# Host side of the stock-kernel SUSFS build: starts scripts/kernel-susfs.sh in Docker.
# Usage: scripts/run-kernel-susfs.sh        (env JOBS, default 12, is passed through)
# Needs the pinned sources and toolchain under /data/zephyr-build/kernel-susfs (see the
# header of scripts/kernel-susfs.sh). Output: /data/zephyr-build/kernel-susfs/out/boot_b_stock-*.img
# A successful build first moves the previous images to out/prev-<date-time>/.
set -euo pipefail

HERE=$(cd "$(dirname "$0")/.." && pwd)
K=/data/zephyr-build/kernel-susfs

if docker ps --format '{{.Names}}' | grep -qx kernel-build; then
  echo "kernel-build is already running; follow it with: tail -f $K/build.log" >&2
  exit 1
fi
docker rm kernel-build >/dev/null 2>&1 || true
mkdir -p "$K/out" "$K/ccache"
[ -f "$K/build.log" ] && mv "$K/build.log" "$K/build-$(date +%Y%m%d-%H%M%S).log"

# Host UTC offset as a POSIX TZ string (e.g. EAT-03:00): the image has no tzdata, and the
# offset is only used to name out/prev-<date-time> folders.
# POSIX TZ signs are inverted: UTC+03:00 is written EAT-03:00.
OFF=$(date +%z)
SIGN=-; [ "${OFF:0:1}" = - ] && SIGN=+
ARCHIVE_TZ="$(date +%Z)$SIGN${OFF:1:2}:${OFF:3:2}"

STOCK_DIR=${STOCK_DIR:-/data/zephyr-build/stock-404}
docker run -d --name kernel-build \
  -e JOBS -e ARCHIVE_TZ="$ARCHIVE_TZ" \
  -v "$K:/kernel" \
  -v "$STOCK_DIR:/stock:ro" \
  -v "$HERE/scripts/kernel-susfs.sh:/kernel-susfs.sh:ro" \
  fox-builder:22.04 bash -lc '/kernel-susfs.sh > /kernel/build.log 2>&1'

echo "Build started. Follow it with: tail -f $K/build.log"
