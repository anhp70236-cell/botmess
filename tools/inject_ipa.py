#!/usr/bin/env python3
# inject_ipa.py - tiem MWREESP.dylib vao IPA giai ma (khong can macOS, khong can Theos)
#
#   python3 inject_ipa.py <game.ipa> [--dylib MWREESP.dylib] [--out game-mod.ipa]
#
# Script se:
#   1. giai nen IPA
#   2. doc Info.plist -> CFBundleExecutable (ten binary chinh)
#   3. copy dylib vao <App>.app/  (de load bang @executable_path)
#   4. chen LC_LOAD_DYLIB vao binary chinh
#   5. xoa _CodeSignature cu -> dong goi lai thanh IPA moi
#
# Sau do ky bang ESign / Sideloadly / TrollStore. Script KHONG ky.
# Yeu cau: IPA phai la ban DA DECRYPT (khong phai IPA tai tu App Store).

import os
import plistlib
import shutil
import struct
import sys
import tempfile
import zipfile

LC_LOAD_DYLIB = 0xC
MH_MAGIC_64 = 0xFEEDFACF


def align8(n):
    return (n + 7) & ~7


def macho_info(data):
    magic = struct.unpack_from("<I", data, 0)[0]
    if magic != MH_MAGIC_64:
        return None
    ncmds, sizeofcmds = struct.unpack_from("<II", data, 16)
    off = 32
    first_sect = None
    names = []
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        if cmd in (0xC, 0xD, 0x8000001F):
            so = struct.unpack_from("<I", data, off + 8)[0]
            names.append(bytes(data[off + so:off + cmdsize]).split(b"\0")[0].decode(errors="replace"))
        if cmd == 0x19:
            nsects = struct.unpack_from("<I", data, off + 64)[0]
            soff = off + 72
            for _i in range(nsects):
                size = struct.unpack_from("<Q", data, soff + 40)[0]
                offset = struct.unpack_from("<I", data, soff + 48)[0]
                if offset and size and (first_sect is None or offset < first_sect):
                    first_sect = offset
                soff += 80
        off += cmdsize
    return dict(ncmds=ncmds, sizeofcmds=sizeofcmds, names=names,
                end_of_cmds=32 + sizeofcmds, first_sect=first_sect)


def patch_binary(path, install_name):
    data = bytearray(open(path, "rb").read())
    info = macho_info(data)
    if info is None:
        raise SystemExit(f"{path}: khong phai Mach-O 64 arm64 (co the la FAT hoac bi FairPlay)")

    name = install_name.encode() + b"\0"
    cmdsize = align8(24 + len(name))
    blob = struct.pack("<IIIIII", LC_LOAD_DYLIB, cmdsize, 24, 2, 0x10000, 0x10000).ljust(24, b"\0") + name
    blob = blob.ljust(cmdsize, b"\0")

    avail = (info["first_sect"] - info["end_of_cmds"]) if info["first_sect"] else 0
    if install_name in info["names"]:
        print(f"  = binary da co {install_name}, bo qua")
        return
    if avail < len(blob):
        raise SystemExit(f"  ! khong du padding ({avail} < {len(blob)}). Dung insert_dylib hoac ESign inject.")
    o = info["end_of_cmds"]
    data[o:o + len(blob)] = blob
    struct.pack_into("<I", data, 16, info["ncmds"] + 1)
    struct.pack_into("<I", data, 20, info["sizeofcmds"] + len(blob))
    open(path, "wb").write(data)
    print(f"  + da chen LC_LOAD_DYLIB {install_name}")


def zip_dir(root, out_ipa):
    if os.path.exists(out_ipa):
        os.remove(out_ipa)
    with zipfile.ZipFile(out_ipa, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for base, dirs, files in os.walk(root):
            dirs.sort()
            for f in sorted(files):
                full = os.path.join(base, f)
                rel = os.path.relpath(full, root)
                if os.path.islink(full):
                    zi = zipfile.ZipInfo(rel)
                    zi.external_attr = (0o120755 << 16)
                    z.writestr(zi, os.readlink(full))
                else:
                    zi = zipfile.ZipInfo(rel)
                    zi.external_attr = (0o100755 << 16) if os.access(full, os.X_OK) else (0o100644 << 16)
                    zi.compress_type = zipfile.ZIP_DEFLATED
                    with open(full, "rb") as src:
                        z.writestr(zi, src.read())


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    opts = {}
    for a in sys.argv[1:]:
        if a.startswith("--") and "=" in a:
            k, v = a[2:].split("=", 1)
            opts[k] = v
    if not args:
        print(__doc__)
        return 1

    ipa = args[0]
    dylib = opts.get("dylib", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "build", "MWREESP.dylib"))
    out = opts.get("out", os.path.splitext(ipa)[0] + "-mod.ipa")
    if not os.path.exists(dylib):
        raise SystemExit(f"khong thay dylib: {dylib}")

    work = tempfile.mkdtemp(prefix="mwre-inject-")
    try:
        print(f"[1/5] giai nen {os.path.basename(ipa)}")
        with zipfile.ZipFile(ipa) as z:
            z.extractall(work)

        payload = os.path.join(work, "Payload")
        apps = [d for d in os.listdir(payload) if d.endswith(".app")] if os.path.isdir(payload) else []
        if not apps:
            raise SystemExit("khong thay Payload/*.app -> khong phai IPA hop le")
        app = os.path.join(payload, apps[0])
        print(f"      app: {apps[0]}")

        print("[2/5] doc Info.plist")
        with open(os.path.join(app, "Info.plist"), "rb") as f:
            pl = plistlib.load(f)
        exe = pl.get("CFBundleExecutable")
        bundle = pl.get("CFBundleIdentifier", "?")
        if not exe:
            raise SystemExit("Info.plist khong co CFBundleExecutable")
        exe_path = os.path.join(app, exe)
        print(f"      bundle id : {bundle}")
        print(f"      executable: {exe}")
        print(f"      min OS    : {pl.get('MinimumOSVersion', '?')}")

        print("[3/5] copy dylib vao .app/")
        dst = os.path.join(app, "MWREESP.dylib")
        shutil.copy2(dylib, dst)

        print("[4/5] chen load command")
        patch_binary(exe_path, "@executable_path/MWREESP.dylib")

        sig = os.path.join(app, "_CodeSignature")
        if os.path.isdir(sig):
            shutil.rmtree(sig)
            print("      - da xoa _CodeSignature cu")

        print("[5/5] dong goi lai")
        zip_dir(work, out)
        print(f"\nOK -> {out}  ({os.path.getsize(out) // 1024} KB)")
        print("Buoc cuoi: ky bang ESign / Sideloadly / TrollStore (chon ky lai toan bo nested code).")
    finally:
        shutil.rmtree(work, ignore_errors=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
