/* Garnet GPU_CC HLOS1 GPU SMMU vote test (first GPU write; user-approved 2026-12-14, GPU.md section 12).
 * Register 0x3d97000 (gpucc-parrot.c gpu_cc_hlos1_vote_gpu_smmu_clk): bit0 vote, bit31 CLK_OFF.
 * One IOCTL: read; abort unless exactly 0x80000000 (stage-H state); set bit0 (RMW);
 * poll CLK_OFF->0 up to 2 ms; clear bit0 (always, restoring the read value); poll up to 2 ms
 * (BRANCH_HALT_VOTED: other voters may keep it on, so no expectation); report.
 * No other register is written. Default build never touches GPU-SMMU pages (0x3da0000+).
 * -DCB_FIRST=a -DCB_LAST=b: only if CLK_OFF went 0 with vote held, double-read 15 regs of CBs a..b
 * (page 0x3dc0000 + n*0x1000, READONLY map) before release; stop on mismatch/all-ones.
 * Without vote a CB3 read killed the SoC (2026-12-14); with vote CB3 SCTLR read OK.
 * -DW1: CB3 (M=0, unused) TTBR0lo/hi MAIR0 TCR: save, write pattern, read back, restore, read back.
 * -DW2: GR0 S2CR0 (stays fault, CBNDX 3), GR1 CBAR3 (S1 trans S2 bypass), GR0 SMR0 = SID 5 mask 0x400 valid;
 *       precheck reset values, read back, restore SMR0 -> S2CR0, read back; CBAR3 left at type 1.
 *       SCTLR/sCR0 never written. (W2b restored CBAR3<-0: rejected by Gunyah -> WHEA. Never write CBAR TYPE=0.)
 * -DW3: ATS translation test on CB3, no stream mapping (SMR/S2CR untouched): CBAR3<-00010000 (S1, S2 bypass,
 *       accepted in W2b; never restored to 0), AArch32 LPAE tables (CBA2R untouched) mapping IOVA 0x60000000 ->
 *       test page, TCR/MAIR0/TTBR0/CONTEXTIDR, TLBIALL+sync, SCTLR=M|TRE|AFE, ATS1PR, poll ATSR, read PAR,
 *       then SCTLR restore (M=0), TTBR0/TCR/MAIR0 restore, TLBIALL+sync, free tables. */
#include <ntddk.h>

#define VOTE_IOCTL CTL_CODE(FILE_DEVICE_UNKNOWN, 0x803, METHOD_BUFFERED, FILE_READ_DATA)
#define VOTE_PA 0x3d97000ULL
#define PAGE_SZ 0x1000u
#define POLLS 200u /* x 10 us */
#define CB_PA 0x3dc0000ULL
#ifndef CB_FIRST
#define CB_FIRST 0
#define CB_LAST (-1)
#endif
#define NCBR (CB_LAST - CB_FIRST + 1)
#define NREG 15
#if defined(W1) || defined(W2) || defined(W3)
#define NVAL 16
#else
#define NVAL (NCBR > 0 ? NCBR * NREG : 1)
#endif
#define GR0_PA 0x3da0000ULL
#define GR1_PA 0x3da1000ULL
/* SCTLR ACTLR TCR2 TTBR0lo/hi TTBR1lo/hi TCR CONTEXTIDR MAIR0 MAIR1 FSR FARlo/hi FSYNR0 */
static const USHORT regoff[NREG] = {0x0, 0x4, 0x10, 0x20, 0x24, 0x28, 0x2c, 0x30, 0x34, 0x38, 0x3c, 0x58, 0x60, 0x64, 0x68};

/* status: 0 ok, 1 map fail, 2 unexpected initial value (no write), 3 CLK_OFF stayed 1 with vote */
/* stop = index of first value not read cleanly (NVAL = all), reason 0 ok 1 map 2 unstable 3 all-ones */
typedef struct { ULONG before, on, on_polls, off, off_polls, status, stop, reason, val[NVAL]; } VOTE_REPLY;

static UNICODE_STRING linkname = RTL_CONSTANT_STRING(L"\\DosDevices\\GarnetSmmuVote");

static NTSTATUS complete(PIRP irp, NTSTATUS status, ULONG_PTR size) {
    irp->IoStatus.Status = status;
    irp->IoStatus.Information = size;
    IoCompleteRequest(irp, IO_NO_INCREMENT);
    return status;
}
static NTSTATUS open_close(PDEVICE_OBJECT dev, PIRP irp) {
    UNREFERENCED_PARAMETER(dev);
    if (IoGetCurrentIrpStackLocation(irp)->MajorFunction == IRP_MJ_CREATE &&
        !SeSinglePrivilegeCheck(RtlConvertLongToLuid(SE_DEBUG_PRIVILEGE), irp->RequestorMode))
        return complete(irp, STATUS_PRIVILEGE_NOT_HELD, 0);
    return complete(irp, STATUS_SUCCESS, 0);
}
static ULONG poll(volatile ULONG *r, BOOLEAN want_on, ULONG *v) {
    ULONG i;
    for (i = 0; i < POLLS; i++) {
        *v = READ_REGISTER_ULONG(r);
        if (!want_on || !(*v & 0x80000000u)) break;
        KeStallExecutionProcessor(10);
    }
    return i;
}
static VOID run(VOTE_REPLY *r) {
    PHYSICAL_ADDRESS a;
    volatile ULONG *reg;
    RtlZeroMemory(r, sizeof(*r));
    a.QuadPart = VOTE_PA;
    reg = (volatile ULONG *)MmMapIoSpaceEx(a, PAGE_SZ, PAGE_READWRITE | PAGE_NOCACHE);
    if (!reg) { r->status = 1; return; }
    r->before = READ_REGISTER_ULONG(reg);
    if (r->before != 0x80000000u) { r->status = 2; goto out; }
    WRITE_REGISTER_ULONG(reg, r->before | 1u);
    r->on_polls = poll(reg, TRUE, &r->on);
    if (r->on & 0x80000000u) r->status = 3;
    else {
#if defined(W1)
        static const USHORT o[4] = {0x20, 0x24, 0x38, 0x30};
        static const ULONG pat[4] = {0x12345000u, 0x00000000u, 0x0044ff04u, 0x00000019u};
        PHYSICAL_ADDRESS c;
        volatile UCHAR *cb;
        ULONG j;
        c.QuadPart = CB_PA + 3ull * PAGE_SZ;
        cb = (volatile UCHAR *)MmMapIoSpaceEx(c, PAGE_SZ, PAGE_READWRITE | PAGE_NOCACHE);
        if (!cb) { r->reason = 1; }
        else {
            for (j = 0; j < 4; j++) r->val[j] = READ_REGISTER_ULONG((volatile ULONG *)(cb + o[j]));
            for (j = 0; j < 4; j++) WRITE_REGISTER_ULONG((volatile ULONG *)(cb + o[j]), pat[j]);
            for (j = 0; j < 4; j++) r->val[4 + j] = READ_REGISTER_ULONG((volatile ULONG *)(cb + o[j]));
            for (j = 0; j < 4; j++) WRITE_REGISTER_ULONG((volatile ULONG *)(cb + o[j]), r->val[j]);
            for (j = 0; j < 4; j++) r->val[8 + j] = READ_REGISTER_ULONG((volatile ULONG *)(cb + o[j]));
            r->val[12] = READ_REGISTER_ULONG((volatile ULONG *)cb); /* SCTLR, untouched */
            MmUnmapIoSpace((PVOID)cb, PAGE_SZ);
        }
#elif defined(W3)
        PHYSICAL_ADDRESS c, lo, hi, bd, tp;
        volatile UCHAR *cb = NULL, *g1 = NULL;
        PUCHAR mem;
        ULONGLONG *l1, *l2, *l3, base, par;
        ULONG sctlr, ttbr0l, ttbr0h, tcr, mair0, i;
        lo.QuadPart = 0; hi.QuadPart = 0xFFFFFFFFFull; bd.QuadPart = 0;
        mem = (PUCHAR)MmAllocateContiguousMemorySpecifyCache(4 * PAGE_SZ, lo, hi, bd, MmNonCached);
        c.QuadPart = CB_PA + 3ull * PAGE_SZ;
        if (mem) cb = (volatile UCHAR *)MmMapIoSpaceEx(c, PAGE_SZ, PAGE_READWRITE | PAGE_NOCACHE);
        c.QuadPart = GR1_PA;
        if (cb) g1 = (volatile UCHAR *)MmMapIoSpaceEx(c, PAGE_SZ, PAGE_READWRITE); /* no NOCACHE: hyp-emulated */
        if (!mem || !cb || !g1) { r->reason = 1; goto w3out; }
        RtlZeroMemory(mem, 4 * PAGE_SZ);
        tp = MmGetPhysicalAddress(mem);
        base = (ULONGLONG)tp.QuadPart;
        l1 = (ULONGLONG *)mem; l2 = (ULONGLONG *)(mem + PAGE_SZ); l3 = (ULONGLONG *)(mem + 2 * PAGE_SZ);
        l1[1] = (base + PAGE_SZ) | 3;              /* VA[31:30]=1 -> L2 table */
        l2[0x100] = (base + 2 * PAGE_SZ) | 3;      /* VA[29:21]=0x100 -> L3 table */
        l3[0] = (base + 3 * PAGE_SZ) | 0x443;      /* page: AF | AP[1]=1 (EL0 RW) | AttrIndx 0 */
        *(volatile ULONG *)(mem + 3 * PAGE_SZ) = 0x47504d55u;
        KeMemoryBarrier();
        r->val[3] = (ULONG)base; r->val[4] = (ULONG)(base >> 32);
        r->val[0] = READ_REGISTER_ULONG((volatile ULONG *)(g1 + 0xc));
        sctlr = READ_REGISTER_ULONG((volatile ULONG *)cb);
        r->val[2] = sctlr;
        if ((r->val[0] != 0 && r->val[0] != 0x00010000u) || (sctlr & 1u)) { r->reason = 4; goto w3out; }
        if (r->val[0] == 0) WRITE_REGISTER_ULONG((volatile ULONG *)(g1 + 0xc), 0x00010000u);
        r->val[1] = READ_REGISTER_ULONG((volatile ULONG *)(g1 + 0xc));
        if (r->val[1] != 0x00010000u) { r->reason = 5; goto w3out; }
        ttbr0l = READ_REGISTER_ULONG((volatile ULONG *)(cb + 0x20));
        ttbr0h = READ_REGISTER_ULONG((volatile ULONG *)(cb + 0x24));
        tcr = READ_REGISTER_ULONG((volatile ULONG *)(cb + 0x30));
        mair0 = READ_REGISTER_ULONG((volatile ULONG *)(cb + 0x38));
        WRITE_REGISTER_ULONG((volatile ULONG *)(cb + 0x30), 0x80800000u); /* EAE, EPD1, T0SZ 0, NC walks */
        WRITE_REGISTER_ULONG((volatile ULONG *)(cb + 0x38), 0x00000044u); /* attr0 normal NC */
        WRITE_REGISTER_ULONG((volatile ULONG *)(cb + 0x20), (ULONG)base);
        WRITE_REGISTER_ULONG((volatile ULONG *)(cb + 0x24), (ULONG)(base >> 32) & 0xffu); /* ASID 0 */
        WRITE_REGISTER_ULONG((volatile ULONG *)(cb + 0x34), 0);
        WRITE_REGISTER_ULONG((volatile ULONG *)(cb + 0x618), 0); /* TLBIALL */
        WRITE_REGISTER_ULONG((volatile ULONG *)(cb + 0x7f0), 0); /* TLBSYNC */
        for (i = 0; i < 1000 && (READ_REGISTER_ULONG((volatile ULONG *)(cb + 0x7f4)) & 1u); i++) KeStallExecutionProcessor(1);
        r->val[12] = i;
        WRITE_REGISTER_ULONG((volatile ULONG *)cb, 0x00000007u); /* M | TRE | AFE */
        r->val[10] = READ_REGISTER_ULONG((volatile ULONG *)cb);
        WRITE_REGISTER_ULONG64((volatile ULONG64 *)(cb + 0x800), 0x60000000ull); /* ATS1PR */
        for (i = 0; i < 1000 && (READ_REGISTER_ULONG((volatile ULONG *)(cb + 0x8f0)) & 1u); i++) KeStallExecutionProcessor(1);
        r->val[6] = i;
        r->val[7] = READ_REGISTER_ULONG((volatile ULONG *)(cb + 0x8f0));
        par = READ_REGISTER_ULONG64((volatile ULONG64 *)(cb + 0x50));
        r->val[8] = (ULONG)par; r->val[9] = (ULONG)(par >> 32);
        WRITE_REGISTER_ULONG((volatile ULONG *)cb, sctlr);
        r->val[11] = READ_REGISTER_ULONG((volatile ULONG *)cb);
        WRITE_REGISTER_ULONG((volatile ULONG *)(cb + 0x20), ttbr0l);
        WRITE_REGISTER_ULONG((volatile ULONG *)(cb + 0x24), ttbr0h);
        WRITE_REGISTER_ULONG((volatile ULONG *)(cb + 0x30), tcr);
        WRITE_REGISTER_ULONG((volatile ULONG *)(cb + 0x38), mair0);
        WRITE_REGISTER_ULONG((volatile ULONG *)(cb + 0x618), 0);
        WRITE_REGISTER_ULONG((volatile ULONG *)(cb + 0x7f0), 0);
        for (i = 0; i < 1000 && (READ_REGISTER_ULONG((volatile ULONG *)(cb + 0x7f4)) & 1u); i++) KeStallExecutionProcessor(1);
        r->val[13] = i;
w3out:
        if (g1) MmUnmapIoSpace((PVOID)g1, PAGE_SZ);
        if (cb) MmUnmapIoSpace((PVOID)cb, PAGE_SZ);
        if (mem) MmFreeContiguousMemorySpecifyCache(mem, 4 * PAGE_SZ, MmNonCached);
#elif defined(W2)
        PHYSICAL_ADDRESS c;
        volatile ULONG *smr0, *s2cr0, *cbar3;
        volatile UCHAR *g0, *g1;
        /* GR0/GR1 are stage-2 unmapped (hyp-emulated): PAGE_NOCACHE makes MmMapIoSpaceEx run
         * dc civac on the range -> CM=1/ISV=0 trap -> injected abort -> WHEA 0x124 (dump smmuw2,
         * 2026-12-14). Map without cache flag, as gpuccprobe stages B-F (every access traps anyway). */
        c.QuadPart = GR0_PA;
        g0 = (volatile UCHAR *)MmMapIoSpaceEx(c, PAGE_SZ, PAGE_READWRITE);
        c.QuadPart = GR1_PA;
        g1 = (volatile UCHAR *)MmMapIoSpaceEx(c, PAGE_SZ, PAGE_READWRITE);
        if (!g0 || !g1) r->reason = 1;
        else {
            smr0 = (volatile ULONG *)(g0 + 0x800);
            s2cr0 = (volatile ULONG *)(g0 + 0xc00);
            cbar3 = (volatile ULONG *)(g1 + 0xc);
            r->val[0] = READ_REGISTER_ULONG(smr0);
            r->val[1] = READ_REGISTER_ULONG(s2cr0);
            r->val[2] = READ_REGISTER_ULONG(cbar3);
            if (r->val[0] != 0 || r->val[1] != 0x00020000u || r->val[2] != 0) r->reason = 4;
            else {
                WRITE_REGISTER_ULONG(s2cr0, 0x00020003u);
                r->val[3] = READ_REGISTER_ULONG(s2cr0);
                WRITE_REGISTER_ULONG(cbar3, 0x00010000u);
                r->val[4] = READ_REGISTER_ULONG(cbar3);
                WRITE_REGISTER_ULONG(smr0, 0x84000005u);
                r->val[5] = READ_REGISTER_ULONG(smr0);
                WRITE_REGISTER_ULONG(smr0, 0);
                r->val[6] = READ_REGISTER_ULONG(smr0);
                r->val[7] = READ_REGISTER_ULONG(cbar3); /* CBAR3 stays type 1: Gunyah rejects 0 (W2b) */
                WRITE_REGISTER_ULONG(s2cr0, 0x00020000u);
                r->val[8] = READ_REGISTER_ULONG(s2cr0);
            }
        }
        if (g1) MmUnmapIoSpace((PVOID)g1, PAGE_SZ);
        if (g0) MmUnmapIoSpace((PVOID)g0, PAGE_SZ);
#else
        LONG n;
        ULONG k = 0;
        r->stop = NCBR > 0 ? NVAL : 0;
        for (n = CB_FIRST; n <= CB_LAST && r->reason == 0; n++) {
            PHYSICAL_ADDRESS c;
            volatile UCHAR *cb;
            ULONG j;
            c.QuadPart = CB_PA + (ULONGLONG)n * PAGE_SZ;
            cb = (volatile UCHAR *)MmMapIoSpaceEx(c, PAGE_SZ, PAGE_READONLY | PAGE_NOCACHE);
            if (!cb) { r->stop = k; r->reason = 1; break; }
            for (j = 0; j < NREG; j++, k++) {
                ULONG a0 = READ_REGISTER_ULONG((volatile ULONG *)(cb + regoff[j]));
                ULONG a1 = READ_REGISTER_ULONG((volatile ULONG *)(cb + regoff[j]));
                r->val[k] = a1;
                if (a0 != a1) { r->stop = k; r->reason = 2; break; }
                if (a1 == 0xFFFFFFFFu) { r->stop = k; r->reason = 3; break; }
            }
            MmUnmapIoSpace((PVOID)cb, PAGE_SZ);
        }
#endif
    }
    WRITE_REGISTER_ULONG(reg, r->before);
    KeStallExecutionProcessor(10);
    r->off_polls = poll(reg, FALSE, &r->off);
out:
    MmUnmapIoSpace((PVOID)reg, PAGE_SZ);
}
static NTSTATUS ioctl(PDEVICE_OBJECT dev, PIRP irp) {
    PIO_STACK_LOCATION s = IoGetCurrentIrpStackLocation(irp);
    VOTE_REPLY *reply = (VOTE_REPLY *)irp->AssociatedIrp.SystemBuffer;
    UNREFERENCED_PARAMETER(dev);
    if (s->Parameters.DeviceIoControl.IoControlCode != VOTE_IOCTL ||
        s->Parameters.DeviceIoControl.InputBufferLength != 0 ||
        s->Parameters.DeviceIoControl.OutputBufferLength != sizeof(*reply) || !reply)
        return complete(irp, STATUS_INVALID_PARAMETER, 0);
    run(reply);
    return complete(irp, STATUS_SUCCESS, sizeof(*reply));
}
static VOID unload(PDRIVER_OBJECT driver) {
    IoDeleteSymbolicLink(&linkname);
    IoDeleteDevice(driver->DeviceObject);
}
NTSTATUS DriverEntry(PDRIVER_OBJECT driver, PUNICODE_STRING registry) {
    UNICODE_STRING name = RTL_CONSTANT_STRING(L"\\Device\\GarnetSmmuVote");
    PDEVICE_OBJECT device;
    NTSTATUS st;
    UNREFERENCED_PARAMETER(registry);
    st = IoCreateDevice(driver, 0, &name, FILE_DEVICE_UNKNOWN, FILE_DEVICE_SECURE_OPEN, FALSE, &device);
    if (!NT_SUCCESS(st)) return st;
    st = IoCreateSymbolicLink(&linkname, &name);
    if (!NT_SUCCESS(st)) { IoDeleteDevice(device); return st; }
    driver->MajorFunction[IRP_MJ_CREATE] = open_close;
    driver->MajorFunction[IRP_MJ_CLOSE] = open_close;
    driver->MajorFunction[IRP_MJ_DEVICE_CONTROL] = ioctl;
    driver->DriverUnload = unload;
    device->Flags &= ~DO_DEVICE_INITIALIZING;
    return STATUS_SUCCESS;
}
