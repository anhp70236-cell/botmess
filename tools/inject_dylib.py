#!/usr/bin/env python3
# inject_dylib.py - chen LC_LOAD_DYLIB vao Mach-O (khong can insert_dylib, khong can macOS)
#
#   python3 inject_dylib.py <binary> [install_name] [--out out_binary]
#
# Vi du:
#   python3 inject_dylib.py Payload/MiniWorldRoyale.app/MiniWorldRoyale @executable_path/MWREESP.dylib
#
# Chi ho tro Mach-O 64-bit (arm64). Thao tac trong phan padding cua header,
# KHONG doi offset cua segment/section -> an toan.
# Sau khi chen PHAI ky lai binary (ldid -S hoac de ESign/Sideloadly ky).

import struct
import sys
import shutil
import os
import math

LC_LOAD_DYLIB = 0xC
MH_MAGIC_64 = 0xFEEDFACF
FAT_MAGIC = 0xCAFEBABE
FAT_MAGIC_64 = 0xCAFEBABF


def align8(n):
    return (n + 7) & ~7


def parse64(data, base=0, label=""):
    magic = struct.unpack_from("<I", data, base)[0]
    if magic != MH_MAGIC_64:
        raise SystemExit(f"{label}: khong phai Mach-O 64 (magic={hex(magic)})")
    cputype, cpusub, filetype, ncmds, sizeofcmds, flags, _ = struct.unpack_from("<iiIIIII", data, base + 4)
    off = base + 32
    cmds = []
    first_sect = None
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        cmds.append((cmd, cmdsize, off))
        if cmd == 0x19:  # LC_SEGMENT_64
            nsects = struct.unpack_from("<I", data, off + 64)[0]
            soff = off + 72
            for _i in range(nsects):
                (sectname, segname) = (data[soff:soff + 16], data[soff + 16:soff + 32])
                size = struct.unpack_from("<Q", data, soff + 40)[0]
                offset = struct.unpack_from("<I", data, soff + 48)[0]
                if offset and size:
                    if first_sect is None or offset < first_sect:
                        first_sect = offset
                soff += 80
        off += cmdsize
    end_of_cmds = base + 32 + sizeofcmds
    return dict(base=base, ncmds=ncmds, sizeofcmds=sizeofcmds, cmds=cmds,
                end_of_cmds=end_of_cmds, first_sect=first_sect,
                cputype=cputype, filetype=filetype)


def build_cmd(install_name):
    name = install_name.encode() + b"\0"
    cmdsize = align8(24 + len(name))
    blob = struct.pack("<IIIIII", LC_LOAD_DYLIB, cmdsize, 24, 2, 0x10000, 0x10000)
    blob = blob.ljust(24, b"\0") + name
    blob = blob.ljust(cmdsize, b"\0")
    return blob


def inject(path, install_name, out=None):
    data = bytearray(open(path, "rb").read())
    base = 0
    label = path

    magic = struct.unpack_from(">I", data, 0)[0]
    if magic in (FAT_MAGIC, FAT_MAGIC_64):
        raise SystemExit("Binary la FAT (nhieu arch). Dung: lipo -thin arm64 <in> -output <out> roi chay lai.")

    info = parse64(data, 0, label)
    if info["filetype"] not in (2, 6):  # MH_EXECUTE / MH_DYLIB
        print(f"! filetype={info['filetype']} (khong phai EXECUTE/DYLIB) - van thu tiep")

    blob = build_cmd(install_name)
    avail = (info["first_sect"] - info["end_of_cmds"]) if info["first_sect"] else 0
    print(f"ncmds={info['ncmds']}  sizeofcmds={info['sizeofcmds']}  "
          f"header->sect1={info['first_sect']}  padding con trong={avail} byte  can={len(blob)}")
    if avail < len(blob):
        raise SystemExit(
            "Khong du cho trong header padding de chen load command.\n"
            "  -> dung insert_dylib (macOS): insert_dylib --strip-codesig --inplace @executable_path/MWREESP.dylib <binary>\n"
            "  -> hoac dung ESign: chon IPA -> Sign -> Inject dylib -> chon MWREESP.dylib")

    o = info["end_of_cmds"]
    data[o:o + len(blob)] = blob
    struct.pack_into("<I", data, 16, info["ncmds"] + 1)
    struct.pack_into("<I", data, 20, info["sizeofcmds"] + len(blob))

    dst = out or path
    open(dst, "wb").write(data)
    print(f"OK -> {dst} : da chen LC_LOAD_DYLIB {install_name}")

    # verify
    chk = parse64(bytearray(open(dst, "rb").read()), 0, dst)
    names = []
    for cmd, cmdsize, off in chk["cmds"]:
        if cmd in (0xC, 0xD, 0x8000001F):
            so = struct.unpack_from("<I", data, off + 8)[0]
            names.append(bytes(data[off + so:off + cmdsize]).split(b"\0")[0].decode())
    print("load dylibs:", names)
    if install_name not in names:
        raise SystemExit("Xac minh that bai")
    print("Luu y: chu ky code da bi vo hieu hoa -> PHAI ky lai (ldid -S / ESign / Sideloadly).")


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--out")]
    out = None
    for a in sys.argv[1:]:
        if a.startswith("--out="):
            out = a.split("=", 1)[1]
    if len(args) < 1:
        print(__doc__)
        raise SystemExit(1)
    binary = args[0]
    name = args[1] if len(args) > 1 else "@executable_path/MWREESP.dylib"
    if out is None:
        out = binary + ".injected"
        shutil.copy2(binary, out)
        inject(out, name, out)
    else:
        shutil.copy2(binary, out)
        inject(out, name, out)
