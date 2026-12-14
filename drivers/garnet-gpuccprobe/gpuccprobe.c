/* Garnet GPUCC read-only probe (stage H: stage F + GPU_CC HLOS1 SMMU vote 0x3d97000 before any SMMU read).
 * One IOCTL, fixed allowlist, PAGE_READONLY maps, no writes, no user address.
 * Each target read twice; stop on mismatch, 0xFFFFFFFF or failed screen.
 * Order (gpu-smmu-ownership.md): GCC CFG_AHB -> GPU_CC CX GDSCR/HW/CX_GMU ->
 * GPU_CC GPU_AHB, HUB_CX_INT -> GCC MEMNOC_GFX, SNOC_DVM_GFX ->
 * GPU_CC_HLOS1_VOTE_GPU_SMMU 0x3d97000 (gpucc-parrot.c; bit31 CLK_OFF, bit0 vote; no screen;
 * read before SMMU so Gunyah's GR-access clock bracket 0x3d96000 cannot mask it) -> SMMU ID0 (0x3da0020;
 * screen S1TS+SMS, NUMSMRG>=6) -> ID1 +0x24, ID2 +0x28, ID7 +0x3c
 * (screen = stage-C values) -> sCR0 +0x000 (screen = stage-D value) ->
 * SMR[0..23] +0x800 (screen 0) then S2CR[0..23] +0xc00 (screen 00020000), NUMSMRG=24 ->
 * GR1 page 0x3da1000: CBAR[0..21] +0x0, CBA2R[0..21] +0x800 (NUMCB=22 from ID1).
 * DO NOT add context-bank pages (0x3dc0000+): EL1 read of CB3 SCTLR 0x3dc3000 killed the
 * SoC into Qualcomm crashdump (2026-12-14, docs/informes/GPU.md section 12).
 * Branch screen ON: (v & 0x80000001) == 1. GDSC screen ON: (v & 0x80000001) == 0x80000000.
 * Pattern: drivers/garnet-smemprobe (MmMapIoSpaceEx READONLY). */
#include <ntddk.h>

#define GPUCC_READ CTL_CODE(FILE_DEVICE_UNKNOWN, 0x803, METHOD_BUFFERED, FILE_READ_DATA)
#define PAGE_SZ 0x1000u
#define GCC_PAGE 0x181000ULL
#define GPUCC_PAGE 0x3d99000ULL
#define VOTE_PAGE 0x3d97000ULL
#define SMMU_PAGE 0x3da0000ULL
#define GR1_PAGE 0x3da1000ULL
#define PLL1_PAGE 0x3d91000ULL
#define GCCVOTE_PAGE 0x162000ULL
#define CXMISC_PAGE 0x3d9e000ULL
#define GMUCM3_PAGE 0x3d7e000ULL
#if defined(STAGE_J)
/* Stage J (GMU state, read-only): gates, then CX_MISC TCM_RET and GMU CM3 page (gmu reg 0x3d68000+0x37000,
 * parrot-gpu.dtsi; offsets gen7_reg.h dword index *4 from 0x3d00000). Unvoted/unclocked GMU read may SError. */
#define NFIXED 12u
#define NSMRG 0u
#define NCB 0u
#elif defined(STAGE_I)
/* Stage I (GMU prereq, gmu-coldboot-v2.md): GPU_CC RCG/divider/branch + PLL1 + GCC GPU branches/vote.
 * No SMMU page, no SMMU vote page. Offsets: gpucc-parrot.c / gcc-parrot.c. */
#define NFIXED 21u
#define NSMRG 0u
#define NCB 0u
#else
#define NFIXED 14u
#define NSMRG 24u
#define NCB 22u
#endif
#define NTARGET (NFIXED + 2u * NSMRG + 2u * NCB)

enum { SCREEN_BRANCH, SCREEN_GDSC, SCREEN_HW, SCREEN_IDR0, SCREEN_IDR1, SCREEN_IDR2, SCREEN_IDR7, SCREEN_SCR0, SCREEN_ZERO, SCREEN_S2CR, SCREEN_CLKON, SCREEN_NONE };
typedef struct { ULONGLONG page; ULONG off; ULONG screen; } TARGET;
static const TARGET targets[NFIXED] = {
#if defined(STAGE_J)
    {GCC_PAGE, 0x004, SCREEN_BRANCH},   /* 0x181004 GCC_GPU_CFG_AHB */
    {GPUCC_PAGE, 0x108, SCREEN_GDSC},   /* 0x3d99108 CX GDSCR */
    {GPUCC_PAGE, 0x13c, SCREEN_BRANCH}, /* 0x3d9913c CX_GMU_CBCR */
    {GPUCC_PAGE, 0x11c, SCREEN_CLKON},  /* 0x3d9911c GPU_CC_AHB_CBCR CLK_OFF=0 */
    {CXMISC_PAGE, 0x0e4, SCREEN_NONE},  /* 0x3d9e0e4 CX_MISC TCM_RET_CNTL (1 = warm) */
    {GMUCM3_PAGE, 0x000, SCREEN_NONE},  /* 0x3d7e000 GMU_CM3_SYSRESET */
    {GMUCM3_PAGE, 0x068, SCREEN_NONE},  /* 0x3d7e068 GMU_CM3_FW_BUSY */
    {GMUCM3_PAGE, 0x070, SCREEN_NONE},  /* 0x3d7e070 GMU_CM3_FW_INIT_RESULT */
    {GMUCM3_PAGE, 0x340, SCREEN_NONE},  /* 0x3d7e340 GMU_GFX_PWR_CLK_STATUS */
    {GMUCM3_PAGE, 0x3b0, SCREEN_NONE},  /* 0x3d7e3b0 GMU_CX_GMU_RPMH_POWER_STATE */
    {GMUCM3_PAGE, 0x600, SCREEN_NONE},  /* 0x3d7e600 GMU_HFI_CTRL_STATUS */
    {GMUCM3_PAGE, 0x738, SCREEN_NONE},  /* 0x3d7e738 GMU_GENERAL_9 */
#elif defined(STAGE_I)
    {GCC_PAGE, 0x004, SCREEN_BRANCH},   /* 0x181004 GCC_GPU_CFG_AHB */
    {GPUCC_PAGE, 0x108, SCREEN_GDSC},   /* 0x3d99108 CX GDSCR */
    {GPUCC_PAGE, 0x53c, SCREEN_HW},     /* 0x3d9953c CX HW_STATUS */
    {GPUCC_PAGE, 0x13c, SCREEN_BRANCH}, /* 0x3d9913c CX_GMU_CBCR */
    {GPUCC_PAGE, 0x144, SCREEN_NONE},   /* 0x3d99144 CXO_CBCR */
    {GPUCC_PAGE, 0x11c, SCREEN_NONE},   /* 0x3d9911c AHB_CBCR */
    {GPUCC_PAGE, 0x148, SCREEN_NONE},   /* 0x3d99148 HUB_CX_INT_CBCR */
    {GPUCC_PAGE, 0x3e8, SCREEN_NONE},   /* 0x3d993e8 HUB_AON_CBCR */
    {GPUCC_PAGE, 0x318, SCREEN_NONE},   /* 0x3d99318 GMU CMD_RCGR (b31 ROOT_OFF, b0 UPDATE) */
    {GPUCC_PAGE, 0x31c, SCREEN_NONE},   /* 0x3d9931c GMU CFG_RCGR (src[10:8], div[4:0]) */
    {GPUCC_PAGE, 0x3ec, SCREEN_NONE},   /* 0x3d993ec HUB CMD_RCGR */
    {GPUCC_PAGE, 0x3f0, SCREEN_NONE},   /* 0x3d993f0 HUB CFG_RCGR */
    {GPUCC_PAGE, 0x42c, SCREEN_NONE},   /* 0x3d9942c HUB_CX_INT_DIV */
    {GPUCC_PAGE, 0x430, SCREEN_NONE},   /* 0x3d99430 HUB_AHB_DIV */
    {GCCVOTE_PAGE, 0x000, SCREEN_NONE}, /* 0x162000 GCC vote: b15 GPU_GPLL0, b16 GPU_GPLL0_DIV (GMU 200 MHz src) */
    {PLL1_PAGE, 0x000, SCREEN_NONE},    /* 0x3d91000 GPU_CC_PLL1 MODE */
    {PLL1_PAGE, 0x004, SCREEN_NONE},    /* 0x3d91004 GPU_CC_PLL1 L_VAL */
    {GCC_PAGE, 0x154, SCREEN_NONE},     /* 0x181154 GCC_DDRSS_GPU_AXI */
    {GCC_PAGE, 0x010, SCREEN_NONE},     /* 0x181010 GCC_GPU_MEMNOC_GFX */
    {GCC_PAGE, 0x018, SCREEN_NONE},     /* 0x181018 GCC_GPU_SNOC_DVM_GFX */
    {GCC_PAGE, 0x008, SCREEN_NONE},     /* 0x181008 GCC_QMIP_GPU_AHB */
#else
    {GCC_PAGE, 0x004, SCREEN_BRANCH},   /* 0x181004 GCC_GPU_CFG_AHB */
    {GPUCC_PAGE, 0x108, SCREEN_GDSC},   /* 0x3d99108 CX GDSCR */
    {GPUCC_PAGE, 0x53c, SCREEN_HW},     /* 0x3d9953c CX HW_STATUS */
    {GPUCC_PAGE, 0x13c, SCREEN_BRANCH}, /* 0x3d9913c CX_GMU_CBCR */
    {GPUCC_PAGE, 0x11c, SCREEN_NONE},   /* 0x3d9911c GPU_CC_AHB_CBCR */
    {GPUCC_PAGE, 0x148, SCREEN_NONE},   /* 0x3d99148 HUB_CX_INT_CBCR */
    {GCC_PAGE, 0x010, SCREEN_NONE},     /* 0x181010 GCC_GPU_MEMNOC_GFX */
    {GCC_PAGE, 0x018, SCREEN_NONE},     /* 0x181018 GCC_GPU_SNOC_DVM_GFX */
    {VOTE_PAGE, 0x000, SCREEN_NONE},    /* 0x3d97000 GPU_CC_HLOS1_VOTE_GPU_SMMU */
    {SMMU_PAGE, 0x020, SCREEN_IDR0},    /* 0x3da0020 GPU SMMU sIDR0 (only after all gates) */
    {SMMU_PAGE, 0x024, SCREEN_IDR1},    /* 0x3da0024 sIDR1 */
    {SMMU_PAGE, 0x028, SCREEN_IDR2},    /* 0x3da0028 sIDR2 */
    {SMMU_PAGE, 0x03c, SCREEN_IDR7},    /* 0x3da003c sIDR7 */
    {SMMU_PAGE, 0x000, SCREEN_SCR0},    /* 0x3da0000 sCR0 */
#endif
};
/* stop: index of first target that failed/was not read (NTARGET = all read);
 * reason: 0 ok, 1 map fail, 2 unstable, 3 all-ones, 4 screen off. */
typedef struct { ULONG value[NTARGET]; ULONG stop, reason; } GPUCC_REPLY;
C_ASSERT(sizeof(GPUCC_REPLY) == 4 * (NTARGET + 2));

static UNICODE_STRING linkname = RTL_CONSTANT_STRING(L"\\DosDevices\\GarnetGpucc");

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
static BOOLEAN screen_ok(ULONG screen, ULONG v) {
    switch (screen) {
    case SCREEN_BRANCH: return (v & 0x80000001u) == 1u;
    case SCREEN_GDSC: return (v & 0x80000001u) == 0x80000000u;
    case SCREEN_HW: return (v & 0x80000000u) != 0;
    case SCREEN_IDR0: return (v & 0x48000000u) == 0x48000000u && (v & 0xffu) >= 6u;
    case SCREEN_IDR1: return v == 0x40000016u;
    case SCREEN_IDR2: return v == 0x00005511u;
    case SCREEN_IDR7: return v == 0x00000024u;
    case SCREEN_SCR0: return v == 0x00220406u;
    case SCREEN_ZERO: return v == 0;
    case SCREEN_S2CR: return v == 0x00020000u;
    case SCREEN_CLKON: return (v & 0x80000000u) == 0;
    default: return TRUE;
    }
}
static VOID run(GPUCC_REPLY *r) {
    PVOID gcc, gpucc, vote = NULL, smmu = NULL, gr1 = NULL, pll1 = NULL, gccvote = NULL, cxmisc = NULL, gmucm3 = NULL;
    PHYSICAL_ADDRESS a;
    ULONG i;
    RtlZeroMemory(r, sizeof(*r));
    a.QuadPart = GCC_PAGE;
    gcc = MmMapIoSpaceEx(a, PAGE_SZ, PAGE_READONLY);
    a.QuadPart = GPUCC_PAGE;
    gpucc = MmMapIoSpaceEx(a, PAGE_SZ, PAGE_READONLY);
    r->stop = NTARGET;
    for (i = 0; i < NTARGET; i++) {
        TARGET t;
        PUCHAR base;
        if (i < NFIXED) t = targets[i];
#if defined(STAGE_I) || defined(STAGE_J)
        else break;
#else
        else if (i < NFIXED + 2u * NSMRG) {
            BOOLEAN smr = i < NFIXED + NSMRG;
            t.page = SMMU_PAGE;
            t.off = (smr ? 0x800u : 0xc00u) + 4u * ((i - NFIXED) % NSMRG);
            t.screen = smr ? SCREEN_ZERO : SCREEN_S2CR;
        } else {
            ULONG k = i - NFIXED - 2u * NSMRG;
            t.page = GR1_PAGE;
            t.off = (k < NCB ? 0u : 0x800u) + 4u * (k % NCB);
            t.screen = SCREEN_NONE;
        }
#endif
        if (t.page == VOTE_PAGE && !vote) {
            a.QuadPart = VOTE_PAGE;
            vote = MmMapIoSpaceEx(a, PAGE_SZ, PAGE_READONLY);
        }
        if (t.page == GR1_PAGE && !gr1) {
            a.QuadPart = GR1_PAGE;
            gr1 = MmMapIoSpaceEx(a, PAGE_SZ, PAGE_READONLY);
        }
        if (t.page == SMMU_PAGE && !smmu) {
            a.QuadPart = SMMU_PAGE;
            smmu = MmMapIoSpaceEx(a, PAGE_SZ, PAGE_READONLY);
        }
        if (t.page == PLL1_PAGE && !pll1) {
            a.QuadPart = PLL1_PAGE;
            pll1 = MmMapIoSpaceEx(a, PAGE_SZ, PAGE_READONLY);
        }
        if (t.page == GCCVOTE_PAGE && !gccvote) {
            a.QuadPart = GCCVOTE_PAGE;
            gccvote = MmMapIoSpaceEx(a, PAGE_SZ, PAGE_READONLY);
        }
        if (t.page == CXMISC_PAGE && !cxmisc) {
            a.QuadPart = CXMISC_PAGE;
            cxmisc = MmMapIoSpaceEx(a, PAGE_SZ, PAGE_READONLY);
        }
        if (t.page == GMUCM3_PAGE && !gmucm3) {
            a.QuadPart = GMUCM3_PAGE;
            gmucm3 = MmMapIoSpaceEx(a, PAGE_SZ, PAGE_READONLY);
        }
        base = (PUCHAR)(t.page == CXMISC_PAGE ? cxmisc : t.page == GMUCM3_PAGE ? gmucm3 : t.page == GCC_PAGE ? gcc : t.page == GPUCC_PAGE ? gpucc : t.page == VOTE_PAGE ? vote :
                        t.page == SMMU_PAGE ? smmu : t.page == PLL1_PAGE ? pll1 : t.page == GCCVOTE_PAGE ? gccvote : gr1);
        ULONG v0, v1;
        if (!base) { r->stop = i; r->reason = 1; break; }
        v0 = READ_REGISTER_ULONG((volatile ULONG *)(base + t.off));
        v1 = READ_REGISTER_ULONG((volatile ULONG *)(base + t.off));
        r->value[i] = v1;
        if (v0 != v1) { r->stop = i; r->reason = 2; break; }
        if (v1 == 0xFFFFFFFFu) { r->stop = i; r->reason = 3; break; }
        if (!screen_ok(t.screen, v1)) { r->stop = i; r->reason = 4; break; }
    }
    if (gmucm3) MmUnmapIoSpace(gmucm3, PAGE_SZ);
    if (cxmisc) MmUnmapIoSpace(cxmisc, PAGE_SZ);
    if (gccvote) MmUnmapIoSpace(gccvote, PAGE_SZ);
    if (pll1) MmUnmapIoSpace(pll1, PAGE_SZ);
    if (gr1) MmUnmapIoSpace(gr1, PAGE_SZ);
    if (smmu) MmUnmapIoSpace(smmu, PAGE_SZ);
    if (vote) MmUnmapIoSpace(vote, PAGE_SZ);
    if (gpucc) MmUnmapIoSpace(gpucc, PAGE_SZ);
    if (gcc) MmUnmapIoSpace(gcc, PAGE_SZ);
}
static NTSTATUS ioctl(PDEVICE_OBJECT dev, PIRP irp) {
    PIO_STACK_LOCATION s = IoGetCurrentIrpStackLocation(irp);
    GPUCC_REPLY *reply = (GPUCC_REPLY *)irp->AssociatedIrp.SystemBuffer;
    UNREFERENCED_PARAMETER(dev);
    if (s->Parameters.DeviceIoControl.IoControlCode != GPUCC_READ ||
        s->Parameters.DeviceIoControl.InputBufferLength != 0 ||
        s->Parameters.DeviceIoControl.OutputBufferLength != sizeof(*reply) || !reply)
        return complete(irp, STATUS_INVALID_PARAMETER, 0);
    run(reply);
    DbgPrint("GarnetGpucc: stop=%u reason=%u\n", reply->stop, reply->reason);
    return complete(irp, STATUS_SUCCESS, sizeof(*reply));
}
static VOID unload(PDRIVER_OBJECT driver) {
    IoDeleteSymbolicLink(&linkname);
    IoDeleteDevice(driver->DeviceObject);
}
NTSTATUS DriverEntry(PDRIVER_OBJECT driver, PUNICODE_STRING registry) {
    UNICODE_STRING name = RTL_CONSTANT_STRING(L"\\Device\\GarnetGpucc");
    PDEVICE_OBJECT device;
    NTSTATUS st;
    UNREFERENCED_PARAMETER(registry);
    st = IoCreateDevice(driver, 0, &name, FILE_DEVICE_UNKNOWN,
                        FILE_DEVICE_SECURE_OPEN, FALSE, &device);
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
