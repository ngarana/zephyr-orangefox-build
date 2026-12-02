#!/usr/bin/env python3
"""Check that a kernel build still provides the symbol CRCs that existing modules expect.

Usage: check-modversions.py VMLINUX_SYMVERS MODULE_DIR_OR_KO... [--nm LLVM_NM]

Each module's __versions table holds the CRC of every kernel symbol it was built against,
so for the stock vendor modules it records the stock kernel's KMI. A symbol whose CRC differs
from the new build makes that module fail to load ("disagrees about version of symbol").
Symbols exported by other modules in the given set are not counted as missing.
Needs `modprobe` (kmod) and an nm that reads arm64 ELF (llvm-nm).
"""
import argparse
import pathlib
import subprocess
import sys


def modversions(ko):
    out = subprocess.run(["modprobe", "--dump-modversions", str(ko)],
                         capture_output=True, text=True, check=True).stdout
    for line in out.splitlines():
        crc, sym = line.split()
        yield sym, int(crc, 16)


def module_exports(ko, nm):
    out = subprocess.run([nm, "--defined-only", str(ko)], capture_output=True, text=True).stdout
    for line in out.splitlines():
        name = line.split()[-1]
        if name.startswith("__ksymtab_"):
            yield name[len("__ksymtab_"):]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("symvers")
    ap.add_argument("modules", nargs="+")
    ap.add_argument("--nm", default="llvm-nm")
    a = ap.parse_args()

    kernel = {}
    for line in open(a.symvers):
        f = line.rstrip("\n").split("\t")
        kernel[f[1]] = int(f[0], 16)

    kos = []
    for m in a.modules:
        p = pathlib.Path(m)
        kos += sorted(p.rglob("*.ko")) if p.is_dir() else [p]
    exported = {s for ko in kos for s in module_exports(ko, a.nm)}

    bad, missing, checked = [], [], 0
    for ko in kos:
        for sym, crc in modversions(ko):
            if sym in kernel:
                checked += 1
                if kernel[sym] != crc:
                    bad.append((ko.name, sym, crc, kernel[sym]))
            elif sym not in exported:
                missing.append((ko.name, sym))

    print(f"{len(kos)} modules, {checked} kernel symbol references checked, "
          f"{len(exported)} symbols exported by the modules themselves")
    for ko, sym, want, have in bad:
        print(f"CRC MISMATCH  {ko}: {sym} module=0x{want:08x} kernel=0x{have:08x}")
    for ko, sym in missing:
        print(f"MISSING       {ko}: {sym}")
    print("OK: every CRC matches" if not bad and not missing
          else f"FAIL: {len(bad)} mismatched, {len(missing)} missing")
    return 1 if bad or missing else 0


if __name__ == "__main__":
    sys.exit(main())
