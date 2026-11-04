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
| `/data/zephyr-build/stock-311/` | Stock 311 images and extracted vendor/odm | no |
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

- `fastboot boot` does not work: the ABL swaps in the init_boot ramdisk. Flash the active slot's (b) recovery instead: `fastboot flash recovery_b OrangeFox-zephyr-v4.img`. recovery_a is still stock.
- Stock recovery: `fastboot flash recovery_b /data/zephyr-build/stock-311/recovery.img`.
- SukiSU Ultra (kernel-module mode) lives in `init_boot_b`. To remove root: `fastboot flash init_boot_b /data/zephyr-build/stock-311/init_boot.img`.

## How decryption works

The phone uses FBE with wrapped keys plus metadata encryption, and the lock-screen PIN goes through Xiaomi's Weaver. Decryption needs all of these in the recovery:

- Xiaomi Weaver HAL (`odm/bin/hw/android.hardware.weaver`) and its VINTF manifest. Without it, vold's `waitForService` blocks forever at "attempting to decrypt".
- `vendor.qti.hardware.qteeconnector@1.0` service plus `-impl`.
- `libGPTEE_vendor` and `libGPQTEEC_vendor`. These are loaded at runtime (dlopen), so `tools/deps.py` misses them.
- The modem partition bind-mounted at `/vendor/firmware_mnt`. The authsec trusted app is loaded from there.
- persist mounted at `/mnt/vendor/persist` with the stock `gpfspath_oem_config.xml`. Never use `/persist`: OrangeFox unmounts it after startup and the Weaver call then hangs.

## Image checksums (sha256)

```
904e5c479f15229883142fd74d45d2001fb98d5ef535b1e989d00d3129c89fb7  OrangeFox-zephyr-v4.img
b9441d52dc25a10757d764015f56ffbb24c44ed8a3595a735f8b0ff73c76905b  OrangeFox-zephyr-v4.zip
9556b03b19d59c7e31d0268bea33c843e9fb32f94f46816b942df49564aebf15  init_boot_b_sukisu-v4.2.0.img
47bb399cd723068e1aa1e58616562d9dc42d80707b211547b8f732fab73cca06  stock-311/boot.img
f21e429426aab3fc689fa4d0be1729dd04cb48a78b3140d69f2f41b6ab6494fe  stock-311/init_boot.img
44603c84fbcdcd91826041a6e8bdde8a0f355af7975d4614c8561456f5be0b6f  stock-311/recovery.img
2373115c6d3e45ee894a2ed9cccd838d720e583a3a6b69fa6c1adfb585d35241  stock-311/vendor_boot.img
9904c83b998ad764be7798c6d4959ebae36851ca875c0f1ede543b5db4110478  stock-311/vbmeta.img
```
