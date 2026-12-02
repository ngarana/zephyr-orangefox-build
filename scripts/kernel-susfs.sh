#!/usr/bin/env bash
# Container side of the stock-kernel SUSFS build (started by scripts/run-kernel-susfs.sh).
#
# Rebuilds the exact stock GKI kernel of HyperOS OS4.0.4.0
#   5.15.211-android13-8-00052-g9233c33c5d42-ab16736911
#   = AOSP kernel/common 9233c33c5d42 (tag android13-5.15-2026-09_r4)
# with SukiSU-Ultra (builtin) and SUSFS added, then swaps only the kernel inside the stock
# boot.img. SukiSU/SUSFS are pinned to the pair in zzh20188 GKI_KernelSU_SUSFS v2.3.0-r8;
# patching follows that repo's build.yml and scripts/susfs_fixes/apply.sh plus the local
# SukiSU/SUSFS compatibility fixes. The make invocation mirrors AOSP build/build.sh
# (LTO=thin, TRIM_NONLISTED_KMI) with the stock toolchain: clang r450784e, pahole 1.23, NDK r23 sysroot.
#
# Layout under /kernel (= /data/zephyr-build/kernel-susfs):
#   common/ KernelSU/ susfs4ksu/   pinned sources (git checkouts)
#   zzh/                           zzh20188/GKI_KernelSU_SUSFS (for apply.sh)
#   toolchain/{clang-r450784e,kernel-build-tools,mkbootimg,ndk-r23}
#   out/build                      build output; out/ gets the images
#   out/prev-<date-time>/          earlier builds' images, moved there by the next good build
# /stock = /data/zephyr-build/stock-404 (read-only)
set -euo pipefail

K=/kernel
C=$K/common
TC=$K/toolchain
OUT=$K/out
O=$OUT/build
STOCK_SHA=9233c33c5d4208f428c51b8b74375920d76a819b
STOCK_TAG=android13-5.15-2026-09_r4
STOCK_RELEASE=5.15.211-android13-8-00052-g9233c33c5d42-ab16736911
SUKISU_SHA=b16e899a555e9b96aa1225f049cd7274820ca5b8
SUSFS_SHA=e30f1502a870434150efb16bd4a0d33277d7da57
JOBS=${JOBS:-12}

step() { echo; echo "=== $* ($(date -u +%H:%M:%S))"; }
die() { echo "ERROR: $*" >&2; exit 1; }

step "Check pinned sources"
[ "$(git -C "$C" rev-parse HEAD)" = "$STOCK_SHA" ] || die "common/ is not at $STOCK_SHA"
[ "$(git -C "$K/KernelSU" rev-parse HEAD)" = "$SUKISU_SHA" ] || die "KernelSU/ is not at $SUKISU_SHA"
[ "$(git -C "$K/susfs4ksu" rev-parse HEAD)" = "$SUSFS_SHA" ] || die "susfs4ksu/ is not at $SUSFS_SHA"
[ -z "$(git -C "$K/susfs4ksu" status --porcelain)" ] || die "susfs4ksu/ has local changes"
[ -x "$TC/clang-r450784e/bin/clang" ] || die "missing $TC/clang-r450784e"

step "Reset common/ and KernelSU/ (drops patches from a previous run)"
git -C "$C" checkout -q -f "$STOCK_SHA"
git -C "$C" clean -q -fdx
git -C "$K/KernelSU" checkout -q -f "$SUKISU_SHA"
git -C "$K/KernelSU" clean -q -fdx

step "Wire in KernelSU (what SukiSU's setup.sh does, minus its git pull)"
ln -sfn ../../KernelSU/kernel "$C/drivers/kernelsu"
printf '\nobj-$(CONFIG_KSU) += kernelsu/\n' >> "$C/drivers/Makefile"
sed -i '/endmenu/i\source "drivers/kernelsu/Kconfig"' "$C/drivers/Kconfig"

step "Apply SUSFS"
cd "$K"
ANDROID_VERSION=android13 KERNEL_VERSION=5.15 KSU_VARIANT=SukiSU OS_PATCH_LEVEL=2026-09 \
  SUB_LEVEL=211 KERNEL_ROOT="$K" SUSFS4KSU="$K/susfs4ksu" KERNEL_PATCHES=/nonexistent \
  LEGACY_SUKISU_CONFIG="" bash "$K/zzh/scripts/susfs_fixes/apply.sh"
cd "$C"
# apply.sh ignores patch failures; any reject means SUSFS is only partly applied.
REJ=$(find . -name '*.rej' -type f -not -path './.git/*')
if [ -n "$REJ" ]; then
  for f in $REJ; do echo "--- $f"; cat "$f"; done
  die "SUSFS patch rejects: $REJ"
fi

step "Fix SukiSU + SUSFS compatibility (su_compat static_key & mount_hide)"
git -C "$K/KernelSU" apply <<'EOF'
diff --git a/kernel/feature/mount_hide.c b/kernel/feature/mount_hide.c
index fb795aec..5977b5ed 100644
--- a/kernel/feature/mount_hide.c
+++ b/kernel/feature/mount_hide.c
@@ -55,9 +55,14 @@
  */
 
 static DEFINE_MUTEX(ksu_mount_hide_mutex);
+#ifdef CONFIG_KSU_SUSFS_SUS_MOUNT
+static bool ksu_mount_hide_enabled __read_mostly = false;
+#else
 static bool ksu_mount_hide_enabled __read_mostly = true;
+#endif
 static bool ksu_mount_hide_running __read_mostly = false;
 
+#ifndef CONFIG_KSU_SUSFS_SUS_MOUNT
 #define KSU_PROC_MAGIC_NAME_MAX 32
 
 static const char *const ksu_proc_magic_names[] = { "mountinfo", "mounts", "mountstats" };
@@ -111,14 +116,20 @@ static bool ksu_should_hide_mount_for_current(void)
     return true;
 }
 
+#endif /* !CONFIG_KSU_SUSFS_SUS_MOUNT */
+
 int ksu_mount_hide_file_open(struct file *file)
 {
+#ifdef CONFIG_KSU_SUSFS_SUS_MOUNT
+    return 0;
+#else
     if (!ksu_should_hide_mount_for_current())
         return 0;
     if (!ksu_path_is_proc_mount_file(file))
         return 0;
 
     return -ENOENT;
+#endif
 }
 
 static int mount_hide_feature_get(u64 *value)
diff --git a/kernel/feature/sucompat.c b/kernel/feature/sucompat.c
index f458e563..e0fad7f1 100644
--- a/kernel/feature/sucompat.c
+++ b/kernel/feature/sucompat.c
@@ -1,7 +1,11 @@
 #define SU_PATH "/system/bin/su"
 #define SH_PATH "/system/bin/sh"
 
+#ifdef KSU_COMPAT_USE_STATIC_KEY
+DEFINE_STATIC_KEY_TRUE(ksu_su_compat_enabled);
+#else
 bool ksu_su_compat_enabled __read_mostly = true;
+#endif
 
 static const char su_path[] = SU_PATH;
 static const char sh_path[] = SH_PATH;
@@ -9,14 +13,25 @@ static const char ksud_path[] = KSUD_PATH;
 
 static int su_compat_feature_get(u64 *value)
 {
+#ifdef KSU_COMPAT_USE_STATIC_KEY
+    *value = static_key_enabled(&ksu_su_compat_enabled) ? 1 : 0;
+#else
     *value = ksu_su_compat_enabled ? 1 : 0;
+#endif
     return 0;
 }
 
 static int su_compat_feature_set(u64 value)
 {
     bool enable = value != 0;
+#ifdef KSU_COMPAT_USE_STATIC_KEY
+    if (enable)
+        static_branch_enable(&ksu_su_compat_enabled);
+    else
+        static_branch_disable(&ksu_su_compat_enabled);
+#else
     ksu_su_compat_enabled = enable;
+#endif
     pr_info("su_compat: set to %d\n", enable);
     return 0;
 }
@@ -220,8 +235,13 @@ int ksu_handle_stat(int *dfd, struct filename **filename, int *flags) {
 #else
 __attribute__((hot)) static __always_inline bool __is_su_allowed(const void **ptr_to_check)
 {
+#ifdef KSU_COMPAT_USE_STATIC_KEY
+    if (!static_branch_likely(&ksu_su_compat_enabled))
+        return false;
+#else
     if (!ksu_su_compat_enabled)
         return false;
+#endif
 
     if (likely(test_thread_flag(TIF_SECCOMP)))
         return false;
diff --git a/kernel/feature/sucompat.h b/kernel/feature/sucompat.h
index 4bc74371..c6aef718 100644
--- a/kernel/feature/sucompat.h
+++ b/kernel/feature/sucompat.h
@@ -3,7 +3,12 @@
 #include <asm/ptrace.h>
 #include <linux/types.h>
 
+#ifdef KSU_COMPAT_USE_STATIC_KEY
+#include <linux/jump_label.h>
+extern struct static_key_true ksu_su_compat_enabled;
+#else
 extern bool ksu_su_compat_enabled;
+#endif
 
 #ifdef CONFIG_KSU_SUSFS
 int ksu_handle_faccessat(int *dfd, struct filename **filename, int *mode, int *__unused_flags);
EOF

step "Configure"
cat >> arch/arm64/configs/gki_defconfig <<'EOF'
CONFIG_TMPFS_XATTR=y
CONFIG_TMPFS_POSIX_ACL=y
CONFIG_KSU=y
CONFIG_KSU_SUSFS=y
CONFIG_KSU_SUSFS_SUS_PATH=y
CONFIG_KSU_SUSFS_SUS_MOUNT=y
CONFIG_KSU_SUSFS_SUS_KSTAT=y
CONFIG_KSU_SUSFS_SPOOF_UNAME=y
CONFIG_KSU_SUSFS_ENABLE_LOG=y
CONFIG_KSU_SUSFS_HIDE_KSU_SUSFS_SYMBOLS=y
CONFIG_KSU_SUSFS_SPOOF_CMDLINE_OR_BOOTCONFIG=y
CONFIG_KSU_SUSFS_OPEN_REDIRECT=y
CONFIG_KSU_SUSFS_SUS_MAP=y
EOF
# Report exactly the stock kernel release (uname -r).
SUFFIX=${STOCK_RELEASE#5.15.211}
sed -i "\$s|^echo \"\$res\"\$|echo \"$SUFFIX\"|" scripts/setlocalversion
grep -qx "echo \"$SUFFIX\"" scripts/setlocalversion || die "setlocalversion edit failed"

export PATH="$TC/clang-r450784e/bin:$TC/kernel-build-tools/linux-x86/bin:$PATH"
export CCACHE_DIR=$K/ccache
# As in build/_setup_env.sh: the build time is the common/ HEAD commit time, which gives the
# stock "Tue Oct 27 11:01:08 UTC 2026"; user/host are build-user@build-host as in stock.
export SOURCE_DATE_EPOCH=$(git -C "$C" log -1 --pretty=%ct)
export KBUILD_BUILD_TIMESTAMP="$(LC_ALL=C TZ=UTC date -d "@$SOURCE_DATE_EPOCH")"
export KBUILD_BUILD_USER=build-user KBUILD_BUILD_HOST=build-host KBUILD_BUILD_VERSION=1
export KCFLAGS="-D__ANDROID_COMMON_KERNEL__"
# NDK sysroot for userprogs, so CC_CAN_LINK=y as in stock (NDK_TRIPLE in build.config.aarch64).
NDK_SYSROOT=$TC/ndk-r23/toolchains/llvm/prebuilt/linux-x86_64/sysroot
export USERCFLAGS="--target=aarch64-linux-android31 --sysroot=$NDK_SYSROOT -Wno-unused-function"
export USERLDFLAGS="-fuse-ld=lld --rtlib=compiler-rt --target=aarch64-linux-android31"
MAKE=(make -C "$C" O="$O" ARCH=arm64 LLVM=1 CC="ccache clang" -j"$JOBS")

rm -rf "$O"; mkdir -p "$O"
"${MAKE[@]}" gki_defconfig
# build.sh LTO=thin (stock uses full LTO, which needs more RAM than this machine has free)
scripts/config --file "$O/.config" -e LTO_CLANG -d LTO_NONE -e LTO_CLANG_THIN -d LTO_CLANG_FULL -e THINLTO
# build.sh TRIM_NONLISTED_KMI=1: export only the symbols in the GKI KMI symbol lists, as stock does
LISTS=$(set +u; ROOT_DIR=$K KERNEL_DIR=common; . "$C/build.config.gki.aarch64"; echo $KMI_SYMBOL_LIST $ADDITIONAL_KMI_SYMBOL_LISTS)
python3 - $LISTS > "$O/abi_symbollist.raw" <<'EOF'
import configparser, sys
syms = set()
for path in sys.argv[1:]:
    sl = configparser.ConfigParser(allow_no_value=True, strict=False)
    sl.optionxform = str
    sl.read(path)
    for s in sl.sections():
        if s.endswith(("whitelist", "symbol_list")):
            syms.update(sl[s])
print("\n".join(sorted(syms)))
EOF
echo "KMI symbol list: $(wc -l < "$O/abi_symbollist.raw") symbols"
scripts/config --file "$O/.config" -d UNUSED_SYMBOLS -e TRIM_UNUSED_KSYMS \
  --set-str UNUSED_KSYMS_WHITELIST "$O/abi_symbollist.raw"
"${MAKE[@]}" olddefconfig

scripts/extract-ikconfig /stock/boot.img > "$OUT/stock.config"
echo "--- config changes vs stock (expected: KSU/SUSFS, TMPFS_XATTR/POSIX_ACL, LTO, whitelist path)"
scripts/diffconfig "$OUT/stock.config" "$O/.config" | tee "$OUT/config-vs-stock.txt"

step "Build Image + modules (-j$JOBS)"
"${MAKE[@]}" Image modules

step "Check result"
# '^Linux version 5\.' skips the "Linux version %s (%s)" format string, which comes first.
BUILT=$(grep -m1 '^Linux version 5\.' < <(strings "$O/arch/arm64/boot/Image"))
STOCKV=$(grep -m1 '^Linux version 5\.' < <(strings /stock/boot.img))
echo "built: $BUILT"
echo "stock: $STOCKV"
[ "$BUILT" = "$STOCKV" ] && echo "version string: identical to stock" || echo "WARNING: version string differs from stock"

step "Archive the previous build"
# Only after a successful build, so a failed one never moves the working image away.
# The folder is named after the old files' time, in the host's local time (ARCHIVE_TZ).
shopt -s nullglob
PREVIOUS=("$OUT"/boot_*_stock-*)
shopt -u nullglob
if [ ${#PREVIOUS[@]} -gt 0 ]; then
  PREV=$OUT/prev-$(TZ="${ARCHIVE_TZ:-UTC}" date -r "${PREVIOUS[0]}" +%Y%m%d-%H%M%S)
  mkdir -p "$PREV"
  mv "${PREVIOUS[@]}" "$PREV"/
  echo "previous build moved to $PREV"
else
  echo "no previous build in $OUT"
fi

step "Repack stock boot.img with the new kernel"
NAME=boot_a_stock-$STOCK_RELEASE-sukisu-${SUKISU_SHA:0:7}-susfs-${SUSFS_SHA:0:7}
T=$(mktemp -d)
python3 "$TC/mkbootimg/unpack_bootimg.py" --boot_img /stock/boot.img --out "$T/unpack" \
  --format=mkbootimg -0 > "$T/args"
mapfile -d '' ARGS < "$T/args"
for i in "${!ARGS[@]}"; do
  [ "${ARGS[$i]}" = "--kernel" ] && ARGS[$((i + 1))]="$O/arch/arm64/boot/Image"
done
python3 "$TC/mkbootimg/mkbootimg.py" "${ARGS[@]}" --output "$OUT/$NAME.img"
AVBTOOL=$TC/kernel-build-tools/linux-x86/bin/avbtool
PROPS=()
while IFS= read -r p; do PROPS+=(--prop "$p"); done < <(
  "$AVBTOOL" info_image --image /stock/boot.img | sed -n "s/^ *Prop: \(.*\) -> '\(.*\)'$/\1:\2/p" | awk '!seen[$0]++')
ROLLBACK=$("$AVBTOOL" info_image --image /stock/boot.img | awk '/^Rollback Index:/{print $3}')
# Unsigned hash footer with the stock props and rollback index, like the earlier repacked
# images; it boots only with the unlocked bootloader.
"$AVBTOOL" add_hash_footer --image "$OUT/$NAME.img" --partition_name boot \
  --partition_size "$(stat -c %s /stock/boot.img)" --algorithm NONE \
  --rollback_index "$ROLLBACK" "${PROPS[@]}"
rm -rf "$T"

cp "$O/arch/arm64/boot/Image" "$OUT/$NAME.Image"
cp "$O/.config" "$OUT/$NAME.config"
cp "$O/vmlinux.symvers" "$OUT/$NAME.vmlinux.symvers"
cat > "$OUT/$NAME.txt" <<EOF
kernel/common   $STOCK_SHA ($STOCK_TAG)
SukiSU-Ultra    $SUKISU_SHA
susfs4ksu       $SUSFS_SHA
zzh20188 recipe $(git -C "$K/zzh" rev-parse HEAD)
$BUILT
EOF
cat "$OUT/$NAME.txt"
sha256sum "$OUT/$NAME.img"
echo "BUILD_OK $OUT/$NAME.img"
