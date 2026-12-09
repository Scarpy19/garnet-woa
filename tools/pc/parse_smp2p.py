#!/usr/bin/env python3
"""Decode smp2p_snapshot.ps1 files (Linux qcom smp2p_smem_item). Usage: python3 -I parse_smp2p.py FILE..."""
import struct, sys

DIR = {0x268: "APPS->WPSS", 0x269: "WPSS->APPS"}
for path in sys.argv[1:]:
    data = open(path, "rb").read()
    print(path)
    off = 0
    while off + 20 <= len(data):
        item, result, size, copied = struct.unpack_from("<IiII", data, off)
        body = data[off + 20:off + 20 + copied]
        off += 20 + copied
        print(f" item 0x{item:x} {DIR.get(item, '?')} getex={result} size={size} copied={copied}")
        if len(body) < 20:
            continue
        magic, vf, local, remote, total, valid = struct.unpack_from("<IIHHHH", body)
        flags = struct.unpack_from("<I", body, 16)[0]
        print(f"  magic=0x{magic:08x}{'' if magic == 0x504d5324 else ' BAD'} version={vf & 0xff} "
              f"features=0x{vf >> 8:x} local={local} remote={remote} total={total} valid={valid} flags=0x{flags:x}")
        for i in range(min(valid, 16, (len(body) - 20) // 20)):
            name, value = struct.unpack_from("<16sI", body, 20 + 20 * i)
            print(f"  [{i}] {name.split(bytes(1))[0].decode('ascii', 'replace')!r} = 0x{value:08x}")
