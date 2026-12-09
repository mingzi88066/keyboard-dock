#!/usr/bin/env python3
"""
把 thin Mach-O 标成 arm64e 并重新做 ad-hoc 签名。

Linux 上的 ld64.lld 不认 arm64e，链接产物永远是 cpusubtype=0（arm64 ALL），
dyld 在 arm64e 进程（SpringBoard / Preferences）里会以
"missing compatible architecture (have 'arm64', need 'arm64e')" 拒绝加载。
本脚本做两件事：

1. 把 cputype/cpusubtype 改成 arm64e（0x0100000c / 0x80000002）；
2. 改头会破坏链接器生成的 ad-hoc 签名，所以按 CodeDirectory 格式重签。

用法:
    macho-fix.py <in> <out> <identifier> [arm64e|arm64]
"""
import hashlib
import struct
import sys

MH_MAGIC_64 = 0xfeedfacf
LC_SEGMENT_64 = 0x19
LC_CODE_SIGNATURE = 0x1D

CPU_TYPE_ARM64 = 0x0100000C
CPU_SUBTYPE_ARM64E = 0x80000002

CSMAGIC_EMBEDDED_SIGNATURE = 0xFADE0CC0
CSMAGIC_CODEDIRECTORY = 0xFADE0C02
CSSLOT_CODEDIRECTORY = 0
CS_ADHOC = 0x00000002

PAGE = 4096
HASH_SIZE = 32
HASH_TYPE_SHA256 = 2
CD_VERSION = 0x20400
CD_HEADER_SIZE = 88


def align(v, a):
    return (v + a - 1) // a * a


def main():
    if len(sys.argv) < 4:
        print(__doc__)
        return 1
    src, dst, ident = sys.argv[1], sys.argv[2], sys.argv[3]
    arch = sys.argv[4] if len(sys.argv) > 4 else "arm64e"

    data = bytearray(open(src, "rb").read())
    magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds = struct.unpack_from("<IiiIII", data, 0)
    if magic != MH_MAGIC_64:
        raise SystemExit("不是 thin 64 位 Mach-O: %s" % src)

    # ---- 找 load command
    off = 32
    cs_off = le_off = None
    old_sig_off = old_sig_size = 0
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        if cmd == LC_CODE_SIGNATURE:
            cs_off = off
            old_sig_off, old_sig_size = struct.unpack_from("<II", data, off + 8)
        elif cmd == LC_SEGMENT_64:
            if bytes(data[off + 8:off + 24]).rstrip(b"\x00") == b"__LINKEDIT":
                le_off = off
        off += cmdsize
    if cs_off is None or le_off is None:
        raise SystemExit("找不到 LC_CODE_SIGNATURE / __LINKEDIT")

    code_limit = old_sig_off
    nslots = (code_limit + PAGE - 1) // PAGE
    ident_b = ident.encode() + b"\x00"
    hash_offset = align(CD_HEADER_SIZE + len(ident_b), 8)
    cd_len = hash_offset + nslots * HASH_SIZE
    sb_len = 20 + cd_len

    # dyld 要求 codeLimit == LC_CODE_SIGNATURE.dataoff
    # （否则报 "code signature does not cover entire file up to signature"）
    # 所以签名必须紧贴 codeLimit 写，而不是追加到文件末尾
    sig_off = code_limit
    total_len = sig_off + sb_len
    fileoff = struct.unpack_from("<Q", data, le_off + 40)[0]
    new_filesize = total_len - fileoff

    # ---- 1. 头和 load command 先定稿（这些字节都落在 codeLimit 内，必须参与哈希）
    struct.pack_into("<I", data, 4, CPU_TYPE_ARM64)
    struct.pack_into("<I", data, 8, CPU_SUBTYPE_ARM64E if arch == "arm64e" else 0)
    struct.pack_into("<II", data, cs_off + 8, sig_off, sb_len)
    struct.pack_into("<Q", data, le_off + 32, align(new_filesize, 0x4000))  # vmsize
    struct.pack_into("<Q", data, le_off + 48, new_filesize)                 # filesize

    if len(data) < total_len:
        data.extend(b"\x00" * (total_len - len(data)))
    else:
        del data[total_len:]

    # ---- 2. 算页哈希
    hashes = []
    for i in range(nslots):
        page = bytes(data[i * PAGE:min((i + 1) * PAGE, code_limit)])
        if len(page) < PAGE:
            page += b"\x00" * (PAGE - len(page))
        hashes.append(hashlib.sha256(page).digest())

    # ---- 3. CodeDirectory（v=0x20400，88 字节头，全大端）
    cd = bytearray(cd_len)
    struct.pack_into(">IIIIIIIII", cd, 0,
                     CSMAGIC_CODEDIRECTORY, cd_len, CD_VERSION, CS_ADHOC,
                     hash_offset, CD_HEADER_SIZE, 0, nslots, code_limit)
    cd[36] = HASH_SIZE
    cd[37] = HASH_TYPE_SHA256
    cd[38] = 0     # platform
    cd[39] = 12    # log2(pageSize)
    # 40..88: spare2 / scatterOffset / teamOffset / spare3 / codeLimit64 / execSeg* 全 0
    cd[CD_HEADER_SIZE:CD_HEADER_SIZE + len(ident_b)] = ident_b
    for i, h in enumerate(hashes):
        cd[hash_offset + i * HASH_SIZE:hash_offset + (i + 1) * HASH_SIZE] = h

    # ---- 4. 内嵌签名 SuperBlob
    sb = bytearray(sb_len)
    struct.pack_into(">III", sb, 0, CSMAGIC_EMBEDDED_SIGNATURE, sb_len, 1)
    struct.pack_into(">II", sb, 12, CSSLOT_CODEDIRECTORY, 20)
    sb[20:] = cd
    data[sig_off:sig_off + sb_len] = sb

    open(dst, "wb").write(bytes(data))
    print("  %-28s %-7s cpusubtype=0x%08x slots=%d cdhash=%s"
          % (src.split("/")[-1], arch, struct.unpack_from("<I", data, 8)[0], nslots,
             hashlib.sha256(bytes(cd)).hexdigest()[:40]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
