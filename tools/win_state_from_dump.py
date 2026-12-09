#!/usr/bin/env python3
"""Bounded, read-only Windows retained-state extractor for garnet dumps."""
import argparse
import struct
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
from whea_from_dump import Memory, Walker, find_kernel, find_pdb, pdb_symbols, validate_root, modules

def name(w, p):
    return w.read(p + 1376, 15).split(b"\0")[0].decode("ascii", "replace")

def sym(a, mods):
    for b, n, s in mods:
        if b <= a < b + n: return "%s+%#x" % (s, a-b)
    return None

def frames(w, t, mods):
    lo, hi = w.q(t + 48), w.q(t + 56)
    if not (lo < hi and hi - lo <= 0x100000): return []
    for fp in range(lo, hi - 16, 16):
        try:
            nxt, lr = w.q(fp), w.q(fp + 8)
            if fp < nxt < hi and nxt % 16 == 0 and sym(lr, mods):
                out = []
                for _ in range(16):
                    if not (fp < hi - 16): break
                    nxt, lr = w.q(fp), w.q(fp + 8); text = sym(lr, mods)
                    if not (fp < nxt < hi and nxt % 16 == 0 and text): break
                    out.append(text); fp = nxt
                if len(out) >= 2: return out
        except ValueError: pass
    return []

def full_root(mem, image, pa, syms):
    # Bounded 256 MiB low-DDR search: require both kernel image and pool mapping.
    for root in range(0x80000000, 0x90000000, 0x1000):
        try:
            w = Walker(mem, root)
            if w.va(image) != pa: continue
            head = image + syms["PsLoadedModuleList"]
            first = w.q(head)
            w.q(first)
            return w
        except ValueError:
            continue
    return None

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("dump", type=Path); ap.add_argument("--pdb"); ap.add_argument("--scan-mib", type=int, default=64)
    a = ap.parse_args(); mem = Memory(a.dump)
    pa, image, secs, g, age = find_kernel(mem, a.scan_mib * 1048576)
    pdb = find_pdb(a, "ntkrnlmp.pdb", g, age); syms = pdb_symbols(pdb, secs)
    print("kernel PA=%#x VA=%#x RSDS=%s age=%d PDB=%s sections=%d symbols=%d" % (pa,image,g,age,pdb,len(secs),len(syms)))
    if not pdb: syms = __import__("whea_from_dump").FALLBACK.copy()
    required = ("KiInitialProcess","NtBuildNumber","KeNumberProcessors","KiProcessorBlock",
                "PsLoadedModuleList","PsInitialSystemProcess","KiBugCheckActive")
    missing = [x for x in required if x not in syms]
    if missing: raise SystemExit("required symbols unavailable: " + ", ".join(missing))
    w = validate_root(mem, pa, image, syms, expected_cpus=None, strict_prcb=False)
    better = full_root(mem, image, pa, syms)
    if better:
        w = better; print("TTBR1 pool-capable root=%#x" % w.root)
    try:
        mods = modules(w, image + syms["PsLoadedModuleList"])
    except ValueError:
        print("pool state: PsLoadedModuleList target is unmapped by retained root; module/thread/PnP walk unavailable")
        return
    print("kernel VA=%#x PDB=%s age=%d" % (image, g, age))
    print("modules:", "; ".join("%s base=%#x size=%#x" % (n,b,z) for b,z,n in mods
        if n.lower() in ("qcspmi8380.sys","qcgpio.sys","ramdisk.sys","wdf01000.sys","acpi.sys")))
    system = w.q(image + syms["PsInitialSystemProcess"])
    print("System EPROCESS=%#x name=%s KeBugCheckActive=%#x" % (system, name(w, system), w.u(image+syms["KiBugCheckActive"],"I")))
    prcbs = []
    for i in range(w.u(image+syms["KeNumberProcessors"],"I")):
        try:
            p = w.q(image + syms["KiProcessorBlock"] + 8*i); t = w.q(p+8); proc = w.q(t+576)
            state, reason = w.u(t+380,"B"), w.u(t+675,"B"); chain = frames(w,t,mods)
            print("CPU%d PRCB=%#x thread=%#x proc=%s state=%d wait=%d dpc=%d chain=%s" %
                  (i,p,t,name(w,proc),state,reason,w.u(p+2842,"B"), " <- ".join(chain) if chain else "-"))
            prcbs.append((p,t))
        except ValueError:
            print("CPU%d: KiProcessorBlock PRCB is not mapped by retained candidate TTBR1" % i)
    head=system+1432; cur=w.q(head); seen=set(); hits=0
    while cur != head and cur not in seen and len(seen)<1024:
        seen.add(cur); t=cur-1368; chain=frames(w,t,mods)
        joined=" ".join(chain).lower()
        if any(x in joined for x in ("qcspmi8380","wdf01000","acpi","pnp","iopstart")):
            print("SystemThread=%#x state=%d wait=%d chain=%s" % (t,w.u(t+380,"B"),w.u(t+675,"B")," <- ".join(chain))); hits+=1
        cur=w.q(cur)
    print("SystemThreads scanned=%d relevant=%d" % (len(seen),hits))

if __name__ == "__main__":
    main()
