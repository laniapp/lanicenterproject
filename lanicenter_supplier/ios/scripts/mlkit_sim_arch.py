#!/usr/bin/env python3
"""Keep ML Kit linkable on the arm64 iOS simulator and on a real iPhone.

The pods ship one arm64 slice, tagged as iPhone, plus an Intel simulator
slice. The iOS 27 simulator only runs arm64, so a simulator build retags
that slice. A device build copies the original bytes back first.
"""

import fcntl
import os
import shutil
import struct
import sys

FAT_MAGIC = 0xCAFEBABE
MH_MAGIC_64 = 0xFEEDFACF
LC_BUILD_VERSION = 0x32
CPU_ARM64 = 0x0100000C
PLATFORM_IOS = 2
PLATFORM_SIM = 7


def pods_root():
    env = os.environ.get("PODS_ROOT")
    if env:
        return env
    return os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "Pods"))


def framework_binaries(root):
    found = []
    for dirpath, _, files in os.walk(root):
        if "/.mlkit-device-backup/" in dirpath + "/":
            continue
        for name in files:
            parent = os.path.basename(dirpath)
            if parent.endswith(".framework") and name == parent[: -len(".framework")]:
                found.append(os.path.join(dirpath, name))
    return found


def patch_macho(buf, base, size):
    if size < 32 or base + 32 > len(buf):
        return 0
    if struct.unpack_from("<I", buf, base)[0] != MH_MAGIC_64:
        return 0
    ncmds, sizeofcmds = struct.unpack_from("<II", buf, base + 16)
    off = base + 32
    end = min(len(buf), base + size, off + sizeofcmds)
    changed = 0
    for _ in range(ncmds):
        if off + 8 > end:
            break
        cmd, cmdsize = struct.unpack_from("<II", buf, off)
        if cmdsize < 8 or off + cmdsize > len(buf):
            break
        if cmd == LC_BUILD_VERSION and cmdsize >= 24:
            platform = struct.unpack_from("<I", buf, off + 8)[0]
            if platform == PLATFORM_IOS:
                struct.pack_into("<I", buf, off + 8, PLATFORM_SIM)
                changed += 1
        off += cmdsize
    return changed


def patch_ar(data):
    buf = bytearray(data)
    if not buf.startswith(b"!<arch>\n"):
        return bytes(buf), 0
    pos = 8
    changed = 0
    while pos + 60 <= len(buf):
        hdr = bytes(buf[pos : pos + 60])
        if hdr[58:60] != b"`\n":
            break
        try:
            size = int(hdr[48:58].decode().strip() or "0")
        except ValueError:
            break
        name = hdr[:16].decode("ascii", "replace")
        extra = int(name[3:].strip() or "0") if name.startswith("#1/") else 0
        body = pos + 60
        file_start = body + extra
        file_size = size - extra
        if file_size > 32 and file_start + 4 <= len(buf):
            magic = struct.unpack_from("<I", buf, file_start)[0]
            if magic == MH_MAGIC_64:
                changed += patch_macho(buf, file_start, file_size)
        pos = body + size + (size % 2)
    return bytes(buf), changed


def patch_bytes(data):
    if data.startswith(b"!<arch>\n"):
        return patch_ar(data)
    buf = bytearray(data)
    return bytes(buf), patch_macho(buf, 0, len(buf))


def retag_arm64(path):
    data = open(path, "rb").read()
    if len(data) < 8:
        return 0
    magic = struct.unpack(">I", data[:4])[0]
    if magic != FAT_MAGIC:
        patched, count = patch_bytes(data)
        if count:
            open(path, "wb").write(patched)
        return count
    nfat = struct.unpack(">I", data[4:8])[0]
    buf = bytearray(data)
    changed = 0
    for i in range(nfat):
        start = 8 + i * 20
        cputype, _sub, offset, size, _align = struct.unpack(
            ">IIIII", data[start : start + 20]
        )
        if cputype != CPU_ARM64:
            continue
        patched, count = patch_bytes(bytes(buf[offset : offset + size]))
        if count:
            if len(patched) != size:
                raise SystemExit(f"ML Kit slice size changed: {path}")
            buf[offset : offset + size] = patched
            changed += count
    if changed:
        open(path, "wb").write(buf)
    return changed


def ensure_backup(root, backup, binaries):
    tmp = "/tmp/lani-mlkit-device-backup"
    for path in binaries:
        rel = os.path.relpath(path, root)
        dest = os.path.join(backup, rel)
        if os.path.exists(dest):
            continue
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        src = os.path.join(tmp, rel)
        shutil.copy2(src if os.path.exists(src) else path, dest)


def restore(root, backup, binaries):
    for path in binaries:
        rel = os.path.relpath(path, root)
        src = os.path.join(backup, rel)
        if os.path.exists(src):
            shutil.copy2(src, path)


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "sim"
    root = pods_root()
    if not os.path.isdir(root):
        return
    binaries = framework_binaries(root)
    if not binaries:
        return
    backup = os.path.join(root, ".mlkit-device-backup")
    marker = os.path.join(root, ".mlkit-arch")
    os.makedirs(root, exist_ok=True)
    lock_path = os.path.join(root, ".mlkit-arch.lock")
    with open(lock_path, "a") as lock:
        fcntl.flock(lock.fileno(), fcntl.LOCK_EX)
        if os.path.exists(marker) and open(marker).read().strip() == mode:
            return
        ensure_backup(root, backup, binaries)
        restore(root, backup, binaries)
        if mode == "sim":
            for path in binaries:
                retag_arm64(path)
        open(marker, "w").write(mode + "\n")


if __name__ == "__main__":
    main()
