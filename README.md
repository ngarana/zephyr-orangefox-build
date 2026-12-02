# OrangeFox for Redmi Note 17 (zephyr)

OrangeFox R12 (fox_14.1) recovery for the Redmi Note 17 `zephyr`. The phone has a Qualcomm SM6225 (bengal), runs HyperOS OS3.0.311.0.WBUMIXM on Android 16, and uses a GKI 5.15 kernel. The port is based on chickendrop89's `device_xiaomi_unified-recovery` (sm6225ad/tapas).

## Layout

| Path | Contents | In git |
|---|---|---|
| `device_xiaomi_zephyr/` | Device tree: [ngarana/device_xiaomi_zephyr](https://github.com/ngarana/device_xiaomi_zephyr), branch `zephyr`, on top of upstream `fox-14.1` (remote `upstream`) | own repo |
| `scripts/` | Build and sync scripts | yes |
| `docker/Dockerfile` | `fox-builder:22.04` build image | yes |
| `manifests/fox_14.1-pinned.xml` | `repo manifest -r` from 2026-11-04: the exact revision of every source project | yes |
| `patches/` | Local change to OrangeFox's sync script | yes |
| `tools/deps.py` | Finds the vendor/odm shared libraries a binary needs that the recovery lacks (misses dlopen'd libraries) | yes |
| `tree/` | Untouched upstream clone (reference) | no |
| `work` → `/data/zephyr-build/work` | Source checkout (~150 GB) plus ccache | no |
| `/data/zephyr-build/release/` | Built images | no |
| `/data/zephyr-build/stock-311/` | Stock OS3.0.311.0 images and extracted vendor/odm | no |
| `/data/zephyr-build/stock-404/` | Stock OS4.0.4.0 `boot.img` (`boot_a`) and extracted `system_dlkm`/`vendor_dlkm` modules | no |
| `/data/zephyr-build/kernel-susfs/` | Stock kernel + SukiSU + SUSFS build: pinned sources, toolchain, `out/` images (earlier builds in `out/prev-<date-time>/`) | no |
| `/data/zephyr-build/backups/` | Phone partition backups (IMEI/modem, persist, keys) | **never** |

## Recreating the source tree

1. `docker build -t fox-builder:22.04 docker/`
2. Sync `fox_14.1` with OrangeFox's sync script (gitlab.com/OrangeFox/sync, commit `03434a8`). On a flaky network, `scripts/resume_sync.sh` resumes the sync and `scripts/autoresume.sh` watches it, restarting when it stalls.
3. Run the post-sync steps with `patches/orangefox_sync-skip-minimal-manifest.diff` applied as `post_sync.sh --branch 14.1 --path /work/fox_14.1`. The patch skips re-downloading the manifest.

The only edits inside the source tree are OrangeFox's own sync patches (vold, build/make, system/core, vendor/twrp, update_engine). To pin the exact revisions, copy `manifests/fox_14.1-pinned.xml` into `.repo/manifests/` and `repo init -m` it.

## Building

```
scripts/run-build.sh            # normal build (~20-30 min; ~10 min with warm ccache)
scripts/run-build.sh nocrypt    # diagnostic build without decryption
tail -f /data/zephyr-build/work/build.log
```

Output: `work/fox_14.1/out/target/product/zephyr/OrangeFox-*.img`.

## Flashing and restoring

- `fastboot boot` does not work: the ABL swaps in the init_boot ramdisk. Flash the active slot's recovery instead.
- Since the HyperOS OS4.0.4.0.XBUMIXM OTA (Android 17, kernel 5.15.211) the active slot is **a**. `recovery_a` has OrangeFox v7 (flashed 2026-11-29; decryption, touch, haptics and clock tested on OS4) and `boot_a` has the rebuilt 5.15.211 SukiSU + SUSFS kernel. `recovery_b` still has v4 and `boot_b` / `init_boot_b` hold the old OS3.0.311.0 slot. The stock OS4 recovery is backed up at `/data/zephyr-build/backups/os4-404/recovery_a.img`, and stock OS4 `boot_a` is at `/data/zephyr-build/stock-404/boot.img`.
- With root, flashing works without the bootloader: push the image, `dd` it to `/dev/block/by-name/recovery_a`, and check its sha256 after `echo 3 > /proc/sys/vm/drop_caches`. Before flashing, check that every binary's symbols resolve against the ramdisk (a stale-library build looks fine and then fails to start).
- Stock recovery: `fastboot flash recovery_a /data/zephyr-build/backups/os4-404/recovery_a.img` (slot B OS3: `/data/zephyr-build/stock-311/recovery.img`).
- Stock kernel: `fastboot flash boot_a /data/zephyr-build/stock-404/boot.img` (slot B OS3: `fastboot flash boot_b /data/zephyr-build/stock-311/boot.img`).
- SukiSU Ultra (kernel-module mode) in `init_boot_<slot>` automatically detects built-in KernelSU in `boot_<slot>` and skips itself, while still giving root if a stock kernel is flashed back. To remove LKM root from slot B: `fastboot flash init_boot_b /data/zephyr-build/stock-311/init_boot.img`.

## Stock kernel with SUSFS

`scripts/run-kernel-susfs.sh` rebuilds the exact stock GKI kernel (`5.15.211-android13-8-00052-g9233c33c5d42-ab16736911`, AOSP `kernel/common` tag `android13-5.15-2026-09_r4`, for OS4.0.4.0) with SukiSU-Ultra `b16e899` (built-in) and SUSFS `e30f150` (the zzh20188 v2.3.0-r8 pair). It uses the stock toolchain verified against AOSP: clang r450784e, pahole 1.23, and the NDK r23 sysroot. Compared with the stock config, the only changes are the KSU/SUSFS options, `TMPFS_XATTR`/`TMPFS_POSIX_ACL`, and thin instead of full LTO.

`scripts/kernel-susfs.sh` also embeds two compatibility fixes applied cleanly onto `KernelSU/` during every build:
- Fixes `ksu_su_compat_enabled` in `KernelSU/kernel/feature/sucompat.{c,h}` from a 1-byte `bool` to `DEFINE_STATIC_KEY_TRUE(ksu_su_compat_enabled)` (16 bytes) so it matches `common/fs/{exec,open,stat}.c` from `susfs4ksu`.
- Disables SukiSU's `mount_hide` (`feature_id=16`) LSM `file_open` hook when `CONFIG_KSU_SUSFS_SUS_MOUNT` is enabled so `/proc/self/{mounts,mountinfo,mountstats}` never fail with `-ENOENT` and instead route through SUSFS's `proc_namespace.c` hooks.

Notes on expected kernel log lines:
- `focaltech_fts: Unknown symbol qts_client_register`: harmless — Xiaomi ships a driver for another panel variant that never loads (`ft3683g_spi` handles touch).
- On Android 16 (OS3), `KernelSU: failed setting sid for 'u:r:zygote_next:s0', err: -22` was expected because `zygote_next` is an Android 17 domain. On Android 17 (OS4.0.4.0), `u:r:zygote_next:s0` resolves normally.

## Upgrading HyperOS (A/B slot navigation & kernel repatching)

### How A/B slots work on this device

The phone uses seamless A/B updates (`_a` and `_b`):
- While running in slot **a**, an OTA writes the new OS (including stock `boot_b`, `init_boot_b`, `recovery_b`, `system_dlkm_b`, `vendor_dlkm_b`) to the **inactive** slot **b**, then switches the active slot to **b** on reboot (and vice versa on the next OTA).
- Check the active slot at any time:
  - In Android: `adb shell getprop ro.boot.slot_suffix` (returns `_a` or `_b`)
  - In fastboot: `fastboot getvar current-slot` (returns `a` or `b`)
- **Before rebooting after an OTA**: use SukiSU Manager's **"Install to Inactive Slot (After OTA)"** so the new slot's `init_boot_<new_slot>` gets SukiSU LKM root. That gives root ADB immediately after booting into the new OS so you can back up stock `boot_<new_slot>` and modules cleanly.
- **Never flash a `boot.img` built for an older HyperOS release onto a newer OTA slot without checking `uname -r` first.** If the kernel sublevel changed (e.g., `5.15.194` → `5.15.211`), `/system_dlkm/lib/modules/<ver>/` (`zram.ko`, `zsmalloc.ko`) will fail `vermagic` checks and the AVB rollback index / props will be stale.
- **Switching slots / rolling back** (in fastboot):
  - Restore the stock kernel for the active slot: `fastboot flash boot_<slot> /data/zephyr-build/stock-<ver>/boot.img`
  - Boot back into the previous OS slot if an update or flash fails to boot: `fastboot set_active <other_slot> && fastboot reboot`

### Step-by-step kernel repatching after a HyperOS OTA

Assume the new OTA booted into slot `<slot>` (`a` or `b`) and release tag `<ver>` (e.g. `404` for `OS4.0.4.0`).

1. **Inspect the new slot and stock kernel over ADB (before rebooting to fastboot)**:
   ```bash
   adb shell '
     uname -a
     cat /proc/version
     echo "slot=$(getprop ro.boot.slot_suffix) os=$(getprop ro.build.version.incremental) sdk=$(getprop ro.build.version.sdk)"
   '
   ```
   Note:
   - Active slot (`_a` or `_b`)
   - Exact kernel release string (e.g. `5.15.211-android13-8-00052-g9233c33c5d42-ab16736911`)
   - Short commit hash after `-g` (e.g. `9233c33c5d42`)
   - Exact build timestamp (e.g. `Tue Oct 27 11:01:08 UTC 2026`)

   If `uname -r` is **identical** to the already-built image in `/data/zephyr-build/kernel-susfs/out/`, you only need to verify `avbtool info_image` matches the new `boot_<slot>` (or repack with the new `boot_<slot>` header) and jump to step 6. If `uname -r` changed, continue below.

2. **Back up the new slot's stock `boot_<slot>` and `.ko` modules**:
   ```bash
   SLOT=a          # or b, matching ro.boot.slot_suffix
   VER=404         # e.g. 404 for OS4.0.4.0
   DST=/data/zephyr-build/stock-$VER
   mkdir -p "$DST/modules/system_dlkm" "$DST/modules/vendor_dlkm"

   DEV_HASH=$(adb shell "sha256sum /dev/block/by-name/boot_$SLOT" | awk '{print $1}')
   adb exec-out "dd if=/dev/block/by-name/boot_$SLOT bs=1M 2>/dev/null" > "$DST/boot.img"
   HOST_HASH=$(sha256sum "$DST/boot.img" | awk '{print $1}')
   [ "$DEV_HASH" = "$HOST_HASH" ] && echo "Backup OK: $HOST_HASH"

   adb exec-out 'tar -cf - -C /system_dlkm/lib/modules .' | tar -xf - -C "$DST/modules/system_dlkm"
   adb exec-out 'tar -cf - -C /vendor_dlkm/lib/modules .' | tar -xf - -C "$DST/modules/vendor_dlkm"
   ```

3. **Find and fetch the exact AOSP `kernel/common` tag matching `-g<sha>`**:
   ```bash
   C=/data/zephyr-build/kernel-susfs/common
   git -C "$C" ls-remote --tags origin 'refs/tags/android13-5.15-*' | grep -B1 '<short_sha>'
   ```
   Once you have the tag (e.g. `android13-5.15-2026-09_r4`) and full 40-char commit SHA (`^{}` line):
   ```bash
   git -C "$C" checkout -q -f HEAD && git -C "$C" clean -q -fdx
   git -C "$C" fetch --depth=1 origin tag <tag>
   git -C "$C" checkout -q -f <tag>
   ```
   Confirm `LC_ALL=C TZ=UTC date -d "@$(git -C "$C" log -1 --pretty=%ct)"` matches the build timestamp in `/proc/version`.

4. **Update the build scripts for the new release**:
   - In `scripts/run-kernel-susfs.sh`: point `STOCK_DIR` default to `/data/zephyr-build/stock-$VER` (or pass `STOCK_DIR=/data/zephyr-build/stock-$VER` on the command line).
   - In `scripts/kernel-susfs.sh`: update `STOCK_SHA`, `STOCK_TAG`, `STOCK_RELEASE`, `OS_PATCH_LEVEL` / `SUB_LEVEL` (in the `apply.sh` call), `SUFFIX=${STOCK_RELEASE#5.15.<sublevel>}`, and `NAME=boot_${SLOT}_stock-...`.

5. **Build the patched kernel and verify symbols & module CRCs**:
   ```bash
   scripts/run-kernel-susfs.sh
   docker wait kernel-build
   tail -n 35 /data/zephyr-build/kernel-susfs/build.log
   ```
   Verify all three checks before flashing:
   - `build.log` prints `version string: identical to stock` and `BUILD_OK /kernel/out/boot_<slot>_stock-....img`.
   - `ksu_su_compat_enabled` is `0x10` (16 bytes) and `ksu_mount_hide_file_open` returns `0`:
     ```bash
     TC=/data/zephyr-build/kernel-susfs/toolchain/clang-r450784e/bin
     "$TC/llvm-nm" -S -n /data/zephyr-build/kernel-susfs/out/build/vmlinux | grep ksu_su_compat_enabled
     "$TC/llvm-objdump" -d --disassemble-symbols=ksu_mount_hide_file_open /data/zephyr-build/kernel-susfs/out/build/vmlinux
     ```
   - Zero CRC mismatches against the pulled `system_dlkm` and `vendor_dlkm` modules (missing vendor symbols from early-boot `vendor_boot` ramdisk are normal; **mismatched must be `0`**):
     ```bash
     python3 tools/check-modversions.py \
       /data/zephyr-build/kernel-susfs/out/boot_${SLOT}_stock-*.vmlinux.symvers \
       "$DST/modules/system_dlkm" "$DST/modules/vendor_dlkm" \
       --nm "$TC/llvm-nm"
     ```

6. **Reboot to fastboot, confirm active slot, flash, and verify**:
   ```bash
   adb reboot bootloader
   fastboot getvar current-slot        # must match SLOT (a or b)
   fastboot flash boot_${SLOT} /data/zephyr-build/kernel-susfs/out/boot_${SLOT}_stock-*.img
   fastboot reboot
   ```
   After boot completes:
   ```bash
   adb wait-for-device && adb shell '
     uname -a
     /data/adb/ksud debug info          # expect runtime_mode: built-in
     /data/adb/ksud susfs status        # expect true
     /data/adb/ksud feature get 16      # expect 0 (disabled)
     /data/adb/modules/zygisksu/bin/zygiskd status
     su 10345 -c "runcon u:r:shell:s0 sh -c \"wc -l /proc/self/mounts /proc/self/mountinfo /proc/self/mountstats; grep -E '\''ksu|meta-overlayfs|adb/modules|hosts|200000'\'' /proc/self/mounts /proc/self/mountinfo || echo CLEAN\""
   '
   ```
   - **Important**: Never edit files inside `/data/adb/modules/zygisksu/` directly — Zygisk Next checks file hashes on startup and will abort with `Module files corrupted`. Use `/data/adb/modules/zygisksu/bin/zygiskd enforce-denylist enabled` and `memory-type anonymous` to configure it instead.
   - Update the SHA-256 table at the bottom of this `README.md` with the new `stock-<ver>/boot.img` and `boot_<slot>_stock-*.img` hashes.

## How decryption works

The phone uses FBE with wrapped keys plus metadata encryption, and the lock-screen PIN goes through Xiaomi's Weaver. Decryption needs all of these in the recovery:

- Xiaomi Weaver HAL (`odm/bin/hw/android.hardware.weaver`) and its VINTF manifest. Without it, vold's `waitForService` blocks forever at "attempting to decrypt".
- `vendor.qti.hardware.qteeconnector@1.0` service plus `-impl`.
- `libGPTEE_vendor` and `libGPQTEEC_vendor`. These are loaded at runtime (dlopen), so `tools/deps.py` misses them.
- The modem partition bind-mounted at `/vendor/firmware_mnt`. The authsec trusted app is loaded from there.
- persist mounted at `/mnt/vendor/persist` with the stock `gpfspath_oem_config.xml`. Never use `/persist`: OrangeFox unmounts it after startup and the Weaver call then hangs.

## Haptics and clock

- Haptics: the vibrator is `leds-qpnp-vibrator-ldo.ko` from vendor_dlkm, which is not in vendor_boot. It is driven through the kernel's built-in `transient` LED trigger (`/sys/class/leds/vibrator/{duration,activate}`), which is TWRP's default haptics path, so no vibrator HAL is needed. The module is in `TW_LOAD_VENDOR_MODULES`, and `init.recovery.qcom.rc` sets the trigger on `twrp.modules.loaded=true`, because the LED does not exist yet at `on boot`. It also writes `state 1`: `state` is the level held during a pulse, and the trigger restores the opposite level afterwards. Its default of 0 leaves the motor running for good after the first pulse (seen in v5). Never write `brightness` there: writing 0 to it detaches the trigger (v6 shipped with haptics dead because of this). Builds before v5 had `TW_NO_HAPTICS` and saved the vibration strengths as 0 in `.foxs`; set them again in Settings → Vibration or with `adb shell twrp set tw_button_vibrate 40` (also `tw_keyboard_vibrate 40`, `tw_action_vibrate 160`).
- Clock: the PM6125 RTC is read-only and counts from about 1970. The real time is the RTC plus the millisecond offset in `/persist/time/ats_2`, which `Fixup_Time_On_Boot` applies correctly. The clock was wrong only because the time zone was OrangeFox's default, CET, instead of UTC+3. The default is now `SAUST-3` (`OF_DEFAULT_TIMEZONE`), but a zone already saved in `.foxs` takes precedence: use Settings → Time zone, UTC+3 with DST **off**. With DST on, the zone string has no DST rule and US dates are applied.

## Image checksums (sha256)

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
