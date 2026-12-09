#!/usr/bin/env python3
"""Read-only WHEA/bugcheck extractor for Qualcomm Windows ARM64 RAM dumps."""
import argparse
import mmap
import re
import struct
import subprocess
import sys
import uuid
from pathlib import Path

MAX_IMAGE_SCAN = 0x4000000
MAX_IMAGE_BYTES = 0x1100000
MAX_RECORD = 0x10000
ARM_SECTION = uuid.UUID("E19E3D16-BC11-11E4-9CAA-C2051D5D46B0")
MEM_SECTION = uuid.UUID("A5BC1114-6F64-4EDE-B863-3E83ED7C83B1")
GENERIC_SECTION = uuid.UUID("9876CCAD-47B4-4BDB-B65E-16F193C4F3DB")
FALLBACK = {
    "KiBugCheckData": 0xcfdc60, "KiInitialProcess": 0xd31580,
    "KiProcessorBlock": 0xd1c500, "PsLoadedModuleList": 0xcdb1e0,
    "NtBuildNumber": 0xc037b4, "KeNumberProcessors": 0xd1aa00,
    "KiBugCheckOriginalData": 0xcd5e00, "KiBugCheckActive": 0xcfdc4c,
    "PsActiveProcessHead": 0xce9c10, "PsInitialSystemProcess": 0xd1aa20,
    "IopRootDeviceNode": 0xd12178,
}


def die(msg):
    raise SystemExit("error: " + msg)


class Memory:
    def __init__(self, dump):
        self.files, self.maps = [], []
        text = (dump / "load.cmm").read_text(errors="replace")
        pairs = re.findall(r"d\.load\.binary\s+(\S+)\s+(0x[0-9a-fA-F]+)", text)
        for name, address in pairs:
            path = dump / name
            if path.is_file() and path.stat().st_size:
                f = path.open("rb")
                self.files.append(f)
                self.maps.append((int(address, 16), name, mmap.mmap(
                    f.fileno(), 0, access=mmap.ACCESS_READ)))
        if not self.maps:
            die("no mapped nonempty .BIN files from load.cmm")

    def read(self, pa, size):
        if size < 0 or size > MAX_RECORD:
            raise ValueError("unsafe read size")
        for base, _, data in self.maps:
            off = pa - base
            if 0 <= off and off + size <= len(data):
                return data[off:off + size]
        raise ValueError("unmapped PA %#x (%#x bytes)" % (pa, size))

    def unpack(self, pa, form):
        return struct.unpack("<" + form, self.read(pa, struct.calcsize(form)))[0]


def guid(raw):
    return uuid.UUID(bytes_le=raw)


def pe_at(mem, pa):
    if mem.read(pa, 2) != b"MZ":
        return None
    e = mem.unpack(pa + 0x3c, "I")
    if e > 0x800 or mem.read(pa + e, 4) != b"PE\0\0":
        return None
    n = mem.unpack(pa + e + 6, "H")
    opt = mem.unpack(pa + e + 20, "H")
    if mem.unpack(pa + e + 24, "H") != 0x20b:
        return None
    image_base = mem.unpack(pa + e + 24 + 24, "Q")
    sections = []
    for i in range(n):
        p = pa + e + 24 + opt + 40 * i
        raw = mem.read(p, 40)
        name = raw[:8].rstrip(b"\0").decode(errors="replace")
        virtual_size, va = struct.unpack_from("<II", raw, 8)
        sections.append((va, max(virtual_size, struct.unpack_from("<I", raw, 16)[0]), name))
    return image_base, sections


def find_kernel(mem, scan):
    for base, name, data in mem.maps:
        if base < 0x100000000:
            continue
        end = min(len(data), scan)
        for off in range(0, end, 0x1000):
            pa = base + off
            try:
                pe = pe_at(mem, pa)
            except ValueError:
                continue
            if not pe:
                continue
            blob = data[off:off + min(MAX_IMAGE_BYTES, len(data) - off)]
            pos = blob.find(b"ntkrnlmp.pdb\0")
            peoff = mem.unpack(pa + 0x3c, "I")
            image_size = mem.unpack(pa + peoff + 24 + 56, "I")
            if (pos >= 24 and pos < image_size and
                    blob[pos - 24:pos - 20] == b"RSDS"):
                g = guid(blob[pos - 20:pos - 4])
                age = struct.unpack_from("<I", blob, pos - 4)[0]
                return pa, pe[0], pe[1], g, age
    die("ntkrnlmp RSDS not found (bounded high-DDR scan)")


def find_pdb(args, pdb_name, g, age):
    if args.pdb:
        return Path(args.pdb)
    key = "%s-%s%s.pdb" % (Path(pdb_name).stem, str(g).replace("-", "").upper(), format(age, "X"))
    candidates = [Path.cwd() / "downloads/symbols" / key,
                  Path(__file__).resolve().parents[1] / "downloads/symbols" / key]
    return next((p for p in candidates if p.is_file()), None)


def pdb_symbols(pdb, sections):
    if not pdb:
        return {}
    try:
        out = subprocess.run(["llvm-pdbutil", "dump", "--publics", str(pdb)],
                             check=True, text=True, stdout=subprocess.PIPE,
                             stderr=subprocess.PIPE).stdout
    except (OSError, subprocess.CalledProcessError) as e:
        die("llvm-pdbutil --publics failed: %s" % e)
    wanted = set(FALLBACK)
    found, pending = {}, None
    for line in out.splitlines():
        m = re.search(r"`([^`]+)`$", line)
        if m and m.group(1) in wanted:
            pending = m.group(1)
            continue
        if pending:
            m = re.search(r"addr = ([0-9A-Fa-f]+):(\d+)", line)
            if m:
                sec, off = int(m.group(1), 10), int(m.group(2), 10)
                if 1 <= sec <= len(sections):
                    found[pending] = sections[sec - 1][0] + off
                pending = None
    return found


class Walker:
    def __init__(self, mem, root):
        self.mem, self.root = mem, root & 0x0000fffffffff000

    def va(self, va):
        if va >> 48 not in (0, 0xffff):
            raise ValueError("non-canonical 48-bit VA %#x" % va)
        table = self.root
        for level, shift in enumerate((39, 30, 21, 12)):
            ent = self.mem.unpack(table + ((va >> shift) & 511) * 8, "Q")
            if not ent & 1:
                raise ValueError("invalid VA %#x level %d" % (va, level))
            if level < 3 and not ent & 2:
                return (ent & 0x0000fffffffff000 & ~((1 << shift) - 1)) | (va & ((1 << shift) - 1))
            table = ent & 0x0000fffffffff000
        return table | (va & 0xfff)

    def read(self, va, size):
        out = bytearray()
        while size:
            pa = self.va(va)
            part = min(size, 0x1000 - (pa & 0xfff))
            out += self.mem.read(pa, part)
            va += part
            size -= part
        return bytes(out)

    def q(self, va):
        return struct.unpack("<Q", self.read(va, 8))[0]

    def u(self, va, form):
        return struct.unpack("<" + form, self.read(va, struct.calcsize(form)))[0]


def severity(x):
    return ["recoverable", "fatal", "corrected", "informational"][x] if x < 4 else "unknown"


def decode_memory(b):
    if len(b) < 73:
        return "memory: short (%d)" % len(b)
    valid, status, pa, mask = struct.unpack_from("<QQQQ", b)
    vals = struct.unpack_from("<8H", b, 32)
    kind = b[72]
    return "memory: valid=%#x status=%#x PA=%#x mask=%#x node/card/module/bank=%s type=%d" % (
        valid, status, pa, mask, "/".join(map(str, vals[:4])), kind)


def decode_generic(b):
    if len(b) < 192:
        return "generic: short (%d)" % len(b)
    valid = struct.unpack_from("<Q", b)[0]
    typ, isa, etype, op, flags, level = struct.unpack_from("<6B", b, 8)
    target, ip = struct.unpack_from("<QQ", b, 160)
    return "generic: valid=%#x type=%d isa=%d error=%d op=%d flags=%#x level=%d target=%#x IP=%#x" % (
        valid, typ, isa, etype, op, flags, level, target, ip)


def decode_arm(b):
    if len(b) < 40:
        return [], "ARM: short (%d)" % len(b)
    valid, count, contexts, length = struct.unpack_from("<IHHI", b)
    affinity = b[12]
    mpidr, midr, running, psci = struct.unpack_from("<QQII", b, 16)
    lines = ["ARM: valid=%#x infos=%d contexts=%d len=%#x affinity=%d MPIDR=%#x MIDR=%#x running=%#x PSCI=%#x" %
             (valid, count, contexts, length, affinity, mpidr, midr, running, psci)]
    pos = 40
    for i in range(min(count, 64)):
        if pos + 32 > len(b):
            lines.append(" ARM[%d]: truncated" % i)
            break
        ver, ln, vb, typ, multiple, flags, info, vfa, pfa = struct.unpack_from("<BBHBHBQQQ", b, pos)
        kind = {2: "cache", 4: "TLB", 8: "bus", 16: "vendor"}.get(typ & 0x1e, "unknown")
        lines.append(" ARM[%d]: v=%d len=%d type=%s(%#x) valid=%#x multiple=%d flags=%#x info=%#x VFA=%#x PFA=%#x" %
                     (i, ver, ln, kind, typ, vb, multiple, flags, info, vfa, pfa))
        if ln < 32:
            break
        pos += ln
    return lines, mpidr


def modules(w, head):
    out, seen = [], set()
    cur = w.q(head)
    for _ in range(512):
        if cur == head or cur in seen:
            break
        seen.add(cur)
        base, size = w.q(cur + 0x30), w.u(cur + 0x40, "I")
        n, buf = w.u(cur + 0x58, "H"), w.q(cur + 0x60)
        name = w.read(buf, min(n, 512)).decode("utf-16le", "replace") if buf and n else "?"
        out.append((base, size, name))
        cur = w.q(cur)
    return out


def symbol(addr, mods):
    for base, size, name in mods:
        if base <= addr < base + size:
            return "%s+%#x" % (name, addr - base)
    return None


def cpu_context(w, image, symbols, mods, mpidr):
    if "KiProcessorBlock" not in symbols:
        return
    cpu = mpidr & 0xff
    prcb = 0
    for i in range(64):
        candidate = w.q(image + symbols["KiProcessorBlock"] + i * 8)
        try:
            if candidate and w.u(candidate + 0x24, "I") == cpu:
                prcb = candidate
                break
        except ValueError:
            continue
    if not prcb:
        print("CPU: MPIDR affinity %d has no readable matching PRCB" % cpu)
        return
    thread = w.q(prcb + 8)
    lo, hi, sp = w.q(thread + 48), w.q(thread + 56), w.q(thread + 88)
    print("CPU: index=%d PRCB=%#x thread=%#x stack=[%#x,%#x) KernelStack=%#x" %
          (cpu, prcb, thread, lo, hi, sp))
    if not (lo <= sp <= hi and hi - lo <= 0x100000):
        print("stack: unavailable/untrusted bounds")
        return
    hits = []
    for off in range(0, min(hi - lo, 0x20000), 8):
        value = w.q(lo + off)
        text = symbol(value, mods)
        if text:
            hits.append("%#x:%s" % (lo + off, text))
    print("stack candidates: " + ("; ".join(hits[:24]) if hits else "none"))


def validate_root(mem, pa, image, symbols, expected_cpus=8, strict_prcb=True):
    # This physical read only bootstraps a candidate. Every kernel datum below
    # is read through its high VA using that candidate as a 48-bit TTBR1 root.
    seed = mem.unpack(pa + symbols["KiInitialProcess"] + 0x28, "Q")
    w = Walker(mem, seed)
    if w.va(image) != pa:
        die("candidate TTBR1 does not map kernel base to its PE PA")
    if (w.q(image + symbols["KiInitialProcess"] + 0x28) & 0x0000fffffffff000) != w.root:
        die("candidate TTBR1 fails virtual KiInitialProcess.DirectoryTableBase check")
    build = w.u(image + symbols["NtBuildNumber"], "I")
    cpus = w.u(image + symbols["KeNumberProcessors"], "I")
    if not (build & 0xf0000000 == 0xf0000000 and 22000 <= (build & 0xffff) <= 24000):
        die("candidate TTBR1 has implausible NtBuildNumber %#x" % build)
    if expected_cpus is not None and cpus != expected_cpus:
        die("candidate TTBR1 has KeNumberProcessors=%d, expected %d" % (cpus, expected_cpus))
    if not 1 <= cpus <= 64:
        die("candidate TTBR1 has implausible KeNumberProcessors=%d" % cpus)
    checked = 0
    for i in range(cpus):
        try:
            prcb = w.q(image + symbols["KiProcessorBlock"] + i * 8)
            if w.u(prcb + 0x24, "I") != i or not w.q(prcb + 8):
                raise ValueError("bad PRCB")
            checked += 1
        except ValueError:
            if strict_prcb:
                die("candidate TTBR1 fails KiProcessorBlock/PRCB validation at CPU %d" % i)
    print("TTBR1: root=%#x validated: NtBuildNumber=%#x KeNumberProcessors=%d KiProcessorBlock/PRCB=%d/%d" %
          (w.root, build, cpus, checked, cpus))
    return w


def main():
    ap = argparse.ArgumentParser(description="Read-only WHEA extractor; no device access.")
    ap.add_argument("dump", type=Path)
    ap.add_argument("--pdb", help="matching ntkrnlmp PDB; default searches downloads/symbols")
    ap.add_argument("--scan-mib", type=int, default=64, help="bounded high-DDR scan per region (default 64)")
    args = ap.parse_args()
    if args.scan_mib < 1 or args.scan_mib > 256:
        die("--scan-mib must be 1..256")
    mem = Memory(args.dump)
    pa, image, secs, g, age = find_kernel(mem, args.scan_mib * 1024 * 1024)
    print("kernel: PA=%#x VA=%#x RSDS=%s age=%d" % (pa, image, g, age))
    pdb = find_pdb(args, "ntkrnlmp.pdb", g, age)
    syms = pdb_symbols(pdb, secs)
    if pdb:
        print("PDB: %s" % pdb)
    elif g == uuid.UUID("7A245C55-B380-53FE-370F-D9643AD7FE5A") and age == 1:
        syms = FALLBACK.copy()
        print("PDB: absent; using documented 22631.2715 RVA fallback")
    else:
        die("matching PDB required (supply --pdb); no RVA fallback for this RSDS")
    missing = set(FALLBACK) - set(syms)
    if missing:
        die("PDB lacks required public symbols: " + ", ".join(sorted(missing)))
    w = validate_root(mem, pa, image, syms)
    data_va = image + syms["KiBugCheckData"]
    words = struct.unpack("<5Q", w.read(data_va, 40))
    print("KiBugCheckData: PA=%#x code=%#x params=%s" %
          (w.va(data_va), words[0], ",".join("%#x" % x for x in words[1:])))
    original = struct.unpack("<5Q", w.read(image + syms["KiBugCheckOriginalData"], 40))
    active = w.u(image + syms["KiBugCheckActive"], "I")
    print("KiBugCheckOriginalData: code=%#x params=%s active=%#x" %
          (original[0], ",".join("%#x" % x for x in original[1:]), active))
    if words[0] != 0x124:
        print("WHEA: not decoded (bugcheck is not 0x124; retained zero/stale RAM is possible).")
        return
    rec = words[2]
    if not rec:
        print("WHEA: param2 record pointer is null")
        return
    head = w.read(rec, 128)
    sig, rev, end, count, sev, valid, length = struct.unpack_from("<4sHIHIII", head)
    if sig not in (b"WHEA", b"CPER") or count > 64 or not (128 <= length <= MAX_RECORD):
        die("invalid WHEA header at %#x (sig=%r sections=%d length=%#x)" % (rec, sig, count, length))
    record = w.read(rec, length)
    print("WHEA: VA=%#x sig=%s rev=%#x sections=%d severity=%s valid=%#x len=%#x record=%#x" %
          (rec, sig.decode("ascii", "replace"), rev, count, severity(sev), valid, length,
           struct.unpack_from("<Q", record, 96)[0]))
    arm_mpidr = None
    for i in range(count):
        d = 128 + i * 72
        if d + 72 > len(record):
            print("section[%d]: descriptor truncated" % i)
            break
        off, size, srev, vb, _, flags = struct.unpack_from("<IIHBBI", record, d)
        typ = guid(record[d + 16:d + 32])
        ssev = struct.unpack_from("<I", record, d + 48)[0]
        print("section[%d]: %s off=%#x len=%#x severity=%s flags=%#x valid=%#x" %
              (i, typ, off, size, severity(ssev), flags, vb))
        if off + size > len(record):
            print(" section: outside record")
            continue
        body = record[off:off + size]
        if typ == ARM_SECTION:
            lines, arm_mpidr = decode_arm(body)
            for line in lines:
                print(line)
        elif typ == MEM_SECTION:
            print(decode_memory(body))
        elif typ == GENERIC_SECTION:
            print(decode_generic(body))
    mods = modules(w, image + syms["PsLoadedModuleList"])
    print("modules: %d (qcspmi8380=%s)" %
          (len(mods), next((("%#x" % b) for b, _, n in mods if n.lower() == "qcspmi8380.sys"), "absent")))
    if arm_mpidr is not None:
        cpu_context(w, image, syms, mods, arm_mpidr)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, struct.error, UnicodeError) as e:
        die(str(e))
