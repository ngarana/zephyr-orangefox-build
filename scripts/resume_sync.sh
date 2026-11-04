#!/usr/bin/env bash
# Resume the OrangeFox 14.1 sync (AOSP projects via the Tsinghua mirror).
# Safe to run repeatedly: repo sync picks up from what is already downloaded.
set -u
W=/home/arch/archlinux/android-tools/zephyr-build

if docker ps --format '{{.Names}}' | grep -qx fox-sync4; then
  echo "fox-sync4 is already running."; exit 0
fi
docker rm -f fox-sync4 >/dev/null 2>&1

# drop stale git lock files left by the interrupted fetches
find "$W/work/fox_14.1/.repo/projects" -name '*.lock' -delete 2>/dev/null
# Interrupted fetches leave partial packs that git never reuses; they filled the disk before.
find "$W/work/fox_14.1/.repo/project-objects" \( -name 'tmp_pack_*' -o -name 'tmp_idx_*' \) -type f -delete 2>/dev/null

docker run -d --name fox-sync4 -v "$W/work":/work \
  -e GIT_CONFIG_COUNT=1 \
  -e GIT_CONFIG_KEY_0='url.https://mirrors.tuna.tsinghua.edu.cn/git/AOSP/.insteadOf' \
  -e GIT_CONFIG_VALUE_0='https://android.googlesource.com/' \
  fox-builder:22.04 bash -lc 'cd /work/fox_14.1 && repo sync -c -j6 --no-clone-bundle --no-tags --retry-fetches=5 2>&1 | tail -c 6000; echo SYNC_EXIT=${PIPESTATUS[0]}'

echo "Started fox-sync4. Watch it with:  docker logs -f fox-sync4"
echo "Size so far: $(du -sh "$W/work/fox_14.1" | cut -f1)"
