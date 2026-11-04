"""Resolve the vendor/odm shared-library closure of an ELF binary.

Usage: python3 -I deps.py <binary> <odm_root> <vendor_root> <recovery_root> <recovery_system_out>
Prints each needed library and where it comes from; libraries already present in the
recovery ramdisk (tree's recovery/root or the built recovery system) are marked as present.
"""
import os
import subprocess
import sys

binary, odm, vendor, rec_root, rec_sys = sys.argv[1:6]
search = [("odm", os.path.join(odm, "lib64")), ("vendor", os.path.join(vendor, "lib64"))]
present_dirs = [os.path.join(rec_root, "vendor/lib64"), os.path.join(rec_root, "system/lib64"),
                os.path.join(rec_sys, "system/lib64"), os.path.join(rec_sys, "vendor/lib64")]


def needed(path):
    out = subprocess.run(["readelf", "-d", path], capture_output=True, text=True).stdout
    return [l.split("[")[1].split("]")[0] for l in out.splitlines() if "(NEEDED)" in l]


seen, queue = {}, needed(binary)
while queue:
    lib = queue.pop(0)
    if lib in seen:
        continue
    where = next((d for d in present_dirs if os.path.exists(os.path.join(d, lib))), None)
    if where:
        seen[lib] = "present"
        continue
    src = next((os.path.join(p, lib) for _, p in search if os.path.exists(os.path.join(p, lib))), None)
    seen[lib] = src or "MISSING"
    if src:
        queue.extend(needed(src))

for lib, src in sorted(seen.items(), key=lambda kv: (kv[1] == "present", kv[0])):
    print(f"{lib}\t{src}")
