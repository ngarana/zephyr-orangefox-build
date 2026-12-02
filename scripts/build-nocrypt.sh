#!/usr/bin/env bash
# Runs inside the fox-builder container: /work = /data/zephyr-build/work
cd /work/fox_14.1 || exit 1
export LC_ALL=C
export ALLOW_MISSING_DEPENDENCIES=true
export FOX_BUILD_DEVICE=zephyr
export FOX_BUILD_TYPE=Unofficial
export ZEPHYR_NOCRYPT=1
source build/envsetup.sh
lunch twrp_zephyr-ap2a-eng || { echo "LUNCH_FAILED"; exit 2; }
# TWRP copies libraries and binaries into the recovery ramdisk in the post-install step of
# phony relink_* modules, which only reruns when their stamp is missing. Without this, an
# incremental build keeps stale copies (e.g. a libminuitwrp.so without vibrate() next to a
# new recovery binary that needs it).
rm -f out/target/product/zephyr/recovery/root/relink_*-timestamp
# 14 GB RAM: cap parallel jobs so Soong/clang don't run the machine out of memory
m -j12 adbd recoveryimage
rc=$?
echo "BUILD_EXIT=$rc"
ls -la out/target/product/zephyr/recovery.img out/target/product/zephyr/OrangeFox-* 2>/dev/null
exit $rc
