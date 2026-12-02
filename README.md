# Redmi Note 17 (zephyr) — OrangeFox Recovery + Custom Kernel

[![License: GPL-3.0](https://img.shields.io/badge/License-GPL%203.0-blue.svg)](https://www.gnu.org/licenses/gpl-3.0.html)
[![Recovery: OrangeFox R12](https://img.shields.io/badge/OrangeFox-R12%20(fox_14.1)-orange.svg)](https://gitlab.com/OrangeFox)
[![Kernel: 5.15 GKI](https://img.shields.io/badge/Kernel-5.15%20GKI-green.svg)](https://www.kernel.org/)
[![SukiSU: Ultra](https://img.shields.io/badge/SukiSU-Ultra-purple.svg)](https://github.com/SukiSU-Ultra/SukiSU-Ultra)
[![SUSFS: susfs4ksu](https://img.shields.io/badge/SUSFS-susfs4ksu-purple.svg)](https://github.com/zhh20188/susfs4ksu)

This repository provides **both** a custom recovery and a patched kernel for the Redmi Note 17 `zephyr` (Qualcomm SM6225 / bengal):

- **OrangeFox Recovery R12** (fox_14.1) — based on chickendrop89's `device_xiaomi_unified-recovery` (sm6225ad/tapas)
- **GKI 5.15 Kernel** with **SukiSU Ultra** (built-in) + **SUSFS** (susfs4ksu v2.3.0-r8) — rebuilt from exact stock sources for each HyperOS OTA

The device runs HyperOS OS3.0.311.0 (Android 16) / OS4.0.4.0 (Android 17) with GKI 5.15.

> **⚠️ Disclaimer**: This is an unofficial build. Flash at your own risk. Unlocking the bootloader and flashing custom recoveries/kernels may void your warranty. The maintainers are not responsible for bricked devices, dead SD cards, or any other damage.

## Prerequisites

- **Docker** (for reproducible builds)
- **repo** tool (`curl https://storage.googleapis.com/git-repo-downloads/repo > ~/bin/repo && chmod +x ~/bin/repo`)
- **adb** and **fastboot** (platform-tools)
- **Python 3** (for module verification scripts)
- ~200 GB free disk space (source + ccache + builds)
- Linux host (tested on Ubuntu 22.04 / Arch)

## Repository Layout

| Path | Contents | Tracked |
|------|----------|---------|
| `device_xiaomi_zephyr/` | Device tree (submodule: `ngarana/device_xiaomi_zephyr`, branch `zephyr`) | submodule |
| `scripts/` | Build, sync, and kernel patching scripts | yes |
| `docker/Dockerfile` | `fox-builder:22.04` build image | yes |
| `manifests/fox_14.1-pinned.xml` | Pinned manifest (`repo manifest -r` from 2026-11-04) | yes |
| `patches/` | Local patches to OrangeFox sync script | yes |
| `tools/deps.py` | Finds vendor/odm shared libraries needed by recovery binaries | yes |
| `tools/check-modversions.py` | Verifies kernel module CRCs against stock modules | yes |

The following are **local build artifacts** (not in git, configured via environment):

| Path (default) | Contents |
|----------------|----------|
| `$WORK_DIR/tree/` | Untouched upstream clone (reference) |
| `$WORK_DIR/work/` | Source checkout (~150 GB) plus ccache |
| `$RELEASE_DIR/` | Built recovery/kernel images |
| `$STOCK_DIR/` | Stock boot images and extracted vendor/odm modules |
| `$KERNEL_SUSFS_DIR/` | Kernel build: pinned sources, toolchain, `out/` images |
| `$BACKUP_DIR/` | Phone partition backups (IMEI/modem, persist, keys) — **never commit** |

Set these via environment or edit `scripts/run-build.sh` / `scripts/run-kernel-susfs.sh`:
```bash
export WORK_DIR=/data/zephyr-build/work
export RELEASE_DIR=/data/zephyr-build/release
export STOCK_DIR=/data/zephyr-build/stock-404
export KERNEL_SUSFS_DIR=/data/zephyr-build/kernel-susfs
export BACKUP_DIR=/data/zephyr-build/backups
```

## Recreating the Source Tree

1. Build the Docker image:
   ```bash
   docker build -t fox-builder:22.04 docker/
   ```

2. Sync OrangeFox `fox_14.1` (commit `03434a8`):
   ```bash
   # On flaky networks, use scripts/resume_sync.sh or scripts/autoresume.sh
   bash -c "$(curl -fsSL https://gitlab.com/OrangeFox/sync/-/raw/03434a8/sync.sh)" 14.1
   ```

3. Apply post-sync patches:
   ```bash
   cd work/fox_14.1
   patch -p1 < ../../patches/orangefox_sync-skip-minimal-manifest.diff
   ./post_sync.sh --branch 14.1 --path "$(pwd)"
   ```

To pin exact revisions, copy `manifests/fox_14.1-pinned.xml` into `.repo/manifests/` and run `repo init -m fox_14.1-pinned.xml`.

## Building

### OrangeFox Recovery
```bash
# Normal build with decryption (~20-30 min; ~10 min with warm ccache)
scripts/run-build.sh

# Diagnostic build without decryption
scripts/run-build.sh nocrypt

# Follow build log
tail -f "$WORK_DIR/build.log"
```

Output: `$WORK_DIR/fox_14.1/out/target/product/zephyr/OrangeFox-*.img`

### Custom Kernel (SukiSU + SUSFS)
```bash
# Requires stock boot.img and modules in $STOCK_DIR (see "Stock Kernel with SUSFS")
scripts/run-kernel-susfs.sh

# Follow build log
tail -f "$KERNEL_SUSFS_DIR/build.log"
```

Output: `$KERNEL_SUSFS_DIR/out/boot_<slot>_stock-*.img`

## Flashing and Restoring

> `fastboot boot` does not work: the ABL swaps in the init_boot ramdisk. Flash the active slot's recovery instead.

### Current Slot Status (as of OS4.0.4.0)
- **Active slot: `a`** — `recovery_a` has OrangeFox v7; `boot_a` has rebuilt 5.15.211 SukiSU + SUSFS kernel
- **Inactive slot: `b`** — `recovery_b` has v4; `boot_b` / `init_boot_b` hold OS3.0.311.0
- Stock OS4 recovery backed up at `$BACKUP_DIR/os4-404/recovery_a.img`
- Stock OS4 `boot_a` at `$STOCK_DIR/boot.img`

### Flash Commands

```bash
# Flash OrangeFox recovery (adjust slot as needed)
fastboot flash recovery_a "$RELEASE_DIR/OrangeFox-zephyr-v7.img"

# Flash stock recovery
fastboot flash recovery_a "$BACKUP_DIR/os4-404/recovery_a.img"   # OS4 slot a
fastboot flash recovery_b "$STOCK_DIR/../stock-311/recovery.img"  # OS3 slot b

# Flash stock kernel
fastboot flash boot_a "$STOCK_DIR/boot.img"        # OS4 slot a
fastboot flash boot_b "$STOCK_DIR/../stock-311/boot.img"  # OS3 slot b

# Remove LKM root (slot b OS3)
fastboot flash init_boot_b "$STOCK_DIR/../stock-311/init_boot.img"
```

### Root Flashing (with root ADB)
```bash
# Push image to device, then dd to partition
adb push "$RELEASE_DIR/OrangeFox-zephyr-v7.img" /tmp/recovery.img
adb shell 'dd if=/tmp/recovery.img of=/dev/block/by-name/recovery_a bs=1M && echo 3 > /proc/sys/vm/drop_caches && sha256sum /dev/block/by-name/recovery_a'
```

> **Before flashing**: verify every binary's symbols resolve against the ramdisk. A stale-library build looks fine but fails to start.

## Stock Kernel with SUSFS

`scripts/run-kernel-susfs.sh` rebuilds the exact stock GKI kernel (`5.15.211-android13-8-00052-g9233c33c5d42-ab16736911`, AOSP `kernel/common` tag `android13-5.15-2026-09_r4`, for OS4.0.4.0) with SukiSU-Ultra `b16e899` (built-in) and SUSFS `e30f150` (zzh20188 v2.3.0-r8). Toolchain: clang r450784e, pahole 1.23, NDK r23 sysroot. Config changes: KSU/SUSFS options, `TMPFS_XATTR`/`TMPFS_POSIX_ACL`, thin LTO.

`scripts/kernel-susfs.sh` embeds two compatibility fixes:
1. `ksu_su_compat_enabled`: 1-byte `bool` → `DEFINE_STATIC_KEY_TRUE(ksu_su_compat_enabled)` (16 bytes) to match `susfs4ksu` `common/fs/{exec,open,stat}.c`
2. Disables SukiSU `mount_hide` (feature_id=16) LSM `file_open` hook when `CONFIG_KSU_SUSFS_SUS_MOUNT` is enabled, so `/proc/self/{mounts,mountinfo,mountstats}` route through SUSFS's `proc_namespace.c` hooks.

### Expected Kernel Log Lines
- `focaltech_fts: Unknown symbol qts_client_register` — harmless (Xiaomi ships driver for unused panel variant)
- `KernelSU: failed setting sid for 'u:r:zygote_next:s0', err: -22` — expected on Android 16 (OS3); resolves normally on Android 17 (OS4)

## Upgrading HyperOS (A/B Slot Navigation & Kernel Repatching)

### How A/B Slots Work
- Seamless A/B updates (`_a` / `_b`): OTA writes to inactive slot, switches on reboot
- Check active slot:
  - Android: `adb shell getprop ro.boot.slot_suffix` (`_a` or `_b`)
  - Fastboot: `fastboot getvar current-slot` (`a` or `b`)
- **Before rebooting after OTA**: use SukiSU Manager's **"Install to Inactive Slot (After OTA)"** so new slot's `init_boot` gets LKM root
- **Never flash older `boot.img` onto newer OTA slot** without checking `uname -r` — kernel sublevel changes break module `vermagic` and AVB rollback
- **Rollback**: `fastboot set_active <other_slot> && fastboot reboot`

### Step-by-Step Kernel Repatching After OTA

Assume new OTA booted into slot `<slot>` (`a` or `b`) with release tag `<ver>` (e.g. `404`).

#### 1. Inspect New Slot (before rebooting to fastboot)
```bash
adb shell '
  uname -a
  cat /proc/version
  echo "slot=$(getprop ro.boot.slot_suffix) os=$(getprop ro.build.version.incremental) sdk=$(getprop ro.build.version.sdk)"
'
```
Record: active slot, kernel release string, short commit hash (`-g<sha>`), build timestamp.

If `uname -r` matches existing `$KERNEL_SUSFS_DIR/out/`, verify `avbtool info_image` and jump to step 6.

#### 2. Back Up Stock `boot_<slot>` and Modules
```bash
SLOT=a          # or b, matching ro.boot.slot_suffix
VER=404         # e.g. 404 for OS4.0.4.0
DST="$STOCK_DIR"  # adjust if using different stock dir
mkdir -p "$DST/modules/system_dlkm" "$DST/modules/vendor_dlkm"

DEV_HASH=$(adb shell "sha256sum /dev/block/by-name/boot_$SLOT" | awk '{print $1}')
adb exec-out "dd if=/dev/block/by-name/boot_$SLOT bs=1M 2>/dev/null" > "$DST/boot.img"
HOST_HASH=$(sha256sum "$DST/boot.img" | awk '{print $1}')
[ "$DEV_HASH" = "$HOST_HASH" ] && echo "Backup OK: $HOST_HASH"

adb exec-out 'tar -cf - -C /system_dlkm/lib/modules .' | tar -xf - -C "$DST/modules/system_dlkm"
adb exec-out 'tar -cf - -C /vendor_dlkm/lib/modules .' | tar -xf - -C "$DST/modules/vendor_dlkm"
```

#### 3. Fetch Exact AOSP `kernel/common` Tag
```bash
C="$KERNEL_SUSFS_DIR/common"
git -C "$C" ls-remote --tags origin 'refs/tags/android13-5.15-*' | grep -B1 '<short_sha>'
```
With the tag (e.g. `android13-5.15-2026-09_r4`) and full 40-char SHA:
```bash
git -C "$C" checkout -q -f HEAD && git -C "$C" clean -q -fdx
git -C "$C" fetch --depth=1 origin tag <tag>
git -C "$C" checkout -q -f <tag>
```
Confirm timestamp: `LC_ALL=C TZ=UTC date -d "@$(git -C "$C" log -1 --pretty=%ct)"`

#### 4. Update Build Scripts for New Release
- `scripts/run-kernel-susfs.sh`: set `STOCK_DIR` default or pass `STOCK_DIR=...`
- `scripts/kernel-susfs.sh`: update `STOCK_SHA`, `STOCK_TAG`, `STOCK_RELEASE`, `OS_PATCH_LEVEL`/`SUB_LEVEL`, `SUFFIX`, `NAME`

#### 5. Build and Verify
```bash
scripts/run-kernel-susfs.sh
docker wait kernel-build
tail -n 35 "$KERNEL_SUSFS_DIR/build.log"
```

**Verify all three checks:**
1. `build.log` shows `version string: identical to stock` and `BUILD_OK ...boot_${SLOT}_stock-....img`
2. Symbol sizes:
   ```bash
   TC="$KERNEL_SUSFS_DIR/toolchain/clang-r450784e/bin"
   "$TC/llvm-nm" -S -n "$KERNEL_SUSFS_DIR/out/build/vmlinux" | grep ksu_su_compat_enabled  # expect 0x10 (16 bytes)
   "$TC/llvm-objdump" -d --disassemble-symbols=ksu_mount_hide_file_open "$KERNEL_SUSFS_DIR/out/build/vmlinux"  # expect ret 0
   ```
3. Zero CRC mismatches:
   ```bash
   python3 tools/check-modversions.py \
     "$KERNEL_SUSFS_DIR/out/boot_${SLOT}_stock-*.vmlinux.symvers" \
     "$DST/modules/system_dlkm" "$DST/modules/vendor_dlkm" \
     --nm "$TC/llvm-nm"
   ```

#### 6. Flash and Verify
```bash
adb reboot bootloader
fastboot getvar current-slot        # must match SLOT
fastboot flash boot_${SLOT} "$KERNEL_SUSFS_DIR/out/boot_${SLOT}_stock-*.img"
fastboot reboot
```

Post-boot verification:
```bash
adb wait-for-device && adb shell '
  uname -a
  /data/adb/ksud debug info          # runtime_mode: built-in
  /data/adb/ksud susfs status        # true
  /data/adb/ksud feature get 16      # 0 (disabled)
  /data/adb/modules/zygisksu/bin/zygiskd status
  su 10345 -c "runcon u:r:shell:s0 sh -c \"wc -l /proc/self/mounts /proc/self/mountinfo /proc/self/mountstats; grep -E 'ksu|meta-overlayfs|adb/modules|hosts|200000' /proc/self/mounts /proc/self/mountinfo || echo CLEAN\""
'
```

> **Important**: Never edit files in `/data/adb/modules/zygisksu/` directly — Zygisk Next checks hashes on startup. Use `/data/adb/modules/zygisksu/bin/zygiskd enforce-denylist enabled` and `memory-type anonymous` to configure.
> Update the SHA-256 table below with new `stock-<ver>/boot.img` and `boot_<slot>_stock-*.img` hashes.

## How Decryption Works

The phone uses FBE with wrapped keys plus metadata encryption. Lock-screen PIN goes through Xiaomi's Weaver. Recovery needs:

- Xiaomi Weaver HAL (`odm/bin/hw/android.hardware.weaver`) + VINTF manifest
- `vendor.qti.hardware.qteeconnector@1.0` service + `-impl`
- `libGPTEE_vendor` and `libGPQTEEC_vendor` (dlopen'd at runtime — `tools/deps.py` misses these)
- Modem partition bind-mounted at `/vendor/firmware_mnt` (authsec trusted app)
- persist mounted at `/mnt/vendor/persist` with stock `gpfspath_oem_config.xml` — **never use `/persist`** (OrangeFox unmounts it, Weaver call hangs)

## Haptics and Clock

- **Haptics**: `leds-qpnp-vibrator-ldo.ko` from vendor_dlkm (not in vendor_boot). Driven via kernel's built-in `transient` LED trigger (`/sys/class/leds/vibrator/{duration,activate}`) — TWRP's default path. Module in `TW_LOAD_VENDOR_MODULES`; `init.recovery.qcom.rc` sets trigger on `twrp.modules.loaded=true` (LED doesn't exist at `on boot`). Writes `state 1` (level held during pulse; trigger restores opposite). **Never write `brightness`** — writing 0 detaches trigger (v6 had dead haptics from this). Pre-v5 builds had `TW_NO_HAPTICS` and saved 0 vibration strengths in `.foxs`; reset via Settings → Vibration or `adb shell twrp set tw_button_vibrate 40` (also `tw_keyboard_vibrate 40`, `tw_action_vibrate 160`).

- **Clock**: PM6125 RTC is read-only (counts from ~1970). Real time = RTC + ms offset in `/persist/time/ats_2` (applied by `Fixup_Time_On_Boot`). Default timezone now `SAUST-3` (`OF_DEFAULT_TIMEZONE`), but `.foxs` saved zone takes precedence. Set Settings → Time zone → UTC+3 **DST off**. With DST on, zone string lacks DST rule and US dates apply.

## Image Checksums (sha256)

```
9da3f2dc4b34b41937d4743583738821cdd4ec2fcffb2647c7d8dca6d55d71e6  OrangeFox-zephyr-v7.img
3221e803e0e63af47cbdd40275f57419b7efe457f92b7b1ec1070b41c961fd38  OrangeFox-zephyr-v7.zip
4fd677d29e59c59219d66ef8ce678d21c20259a9aed2834d1353ca69dd6eded0  backups/os4-404/recovery_a.img (stock OS4.0.4.0)
904e5c479f15229883142fd74d45d2001fb98d5ef535b1e989d00d3129c89fb7  OrangeFox-zephyr-v4.img
b9441d52dc25a10757d764015f56ffbb24c44ed8a3595a735f8b0ff73c76905b  OrangeFox-zephyr-v4.zip
9556b03b19d59c7e31d0268bea33c843e9fb32f94f46816b942df49564aebf15  init_boot_b_sukisu-v4.2.0.img
30e5eddbc3e65ed36d4651fc6775e488a1191519f9d095ef71657eb243daee2b  kernel-susfs/out/prev-20261105-184220/boot_b_stock-5.15.194-android13-8-00015-gf5526d1116e5-ab15004895-sukisu-b16e899-susfs-e30f150.img
1114dac25026816d9760af14e347406351eef501855f7c1f28a5271ef12e0827  kernel-susfs/out/prev-20261118-160458/boot_b_stock-5.15.194-android13-8-00015-gf5526d1116e5-ab15004895-sukisu-b16e899-susfs-e30f150.img
bf5944b523768f16b9bd92a5f83ab0bcc35307ab379e0b36c3075aef5a82120e  kernel-susfs/out/boot_a_stock-5.15.211-android13-8-00052-g9233c33c5d42-ab16736911-sukisu-b16e899-susfs-e30f150.img
841450694619ae2fbca303f9463f627e5f78f46c2d392e69734845348d222bce  stock-404/boot.img
47bb399cd723068e1aa1e58616562d9dc42d80707b211547b8f732fab73cca06  stock-311/boot.img
f21e429426aab3fc689fa4d0be1729dd04cb48a78b3140d69f2f41b6ab6494fe  stock-311/init_boot.img
44603c84fbcdcd91826041a6e8bdde8a0f355af7975d4614c8561456f5be0b6f  stock-311/recovery.img
2373115c6d3e45ee894a2ed9cccd838d720e583a3a6b69fa6c1adfb585d35241  stock-311/vendor_boot.img
9904c83b998ad764be7798c6d4959ebae36851ca875c0f1ede543b5db4110478  stock-311/vbmeta.img
```

## AI Assistance Disclosure

This project was developed with **heavy assistance from Large Language Models**:

- **Claude Code** (Anthropic) — architecture, build scripts, kernel patching logic, documentation
- **Agy** (Google Antigravity) — research, debugging, kernel configuration, AOSP version mapping

All code has been reviewed, tested on hardware, and validated by the human maintainer. The LLM assistance accelerated development but final responsibility for correctness and safety rests with the maintainer.

## License

This project is licensed under the **GNU General Public License v3.0** — see [LICENSE](LICENSE) for details.

The device tree (`device_xiaomi_zephyr/`) is a submodule from [ngarana/device_xiaomi_zephyr](https://github.com/ngarana/device_xiaomi_zephyr) and follows its own license.

OrangeFox Recovery is licensed under GPL-3.0 (see [OrangeFox GitLab](https://gitlab.com/OrangeFox)).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for guidelines on submitting patches, reporting issues, and the development workflow.

## Links

- [OrangeFox Recovery](https://orangefox.recovery/)
- [Device Tree (ngarana/device_xiaomi_zephyr)](https://github.com/ngarana/device_xiaomi_zephyr)
- [SukiSU Ultra](https://github.com/SukiSU-Ultra/SukiSU-Ultra)
- [SUSFS (susfs4ksu)](https://github.com/zhh20188/susfs4ksu)
- [AOSP kernel/common](https://android.googlesource.com/kernel/common/)
