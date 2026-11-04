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
# 14 GB RAM: cap parallel jobs so Soong/clang don't run the machine out of memory
m -j12 adbd recoveryimage
rc=$?
echo "BUILD_EXIT=$rc"
ls -la out/target/product/zephyr/recovery.img out/target/product/zephyr/OrangeFox-* 2>/dev/null
exit $rc
