/* Garnet GPUCC read-only probe (stage D: GPU SMMU power gates, SMMU ID0/1/2/7, then sCR0).
 * One IOCTL, fixed allowlist, PAGE_READONLY maps, no writes, no user address.
 * Each target read twice; stop on mismatch, 0xFFFFFFFF or failed screen.
 * Order (gpu-smmu-ownership.md): GCC CFG_AHB -> GPU_CC CX GDSCR/HW/CX_GMU ->
 * GPU_CC GPU_AHB, HUB_CX_INT -> GCC MEMNOC_GFX, SNOC_DVM_GFX -> SMMU ID0 (0x3da0020;
 * screen S1TS+SMS, NUMSMRG>=6) -> ID1 +0x24, ID2 +0x28, ID7 +0x3c
 * (screen = stage-C values) -> sCR0 +0x000.
 * Branch screen ON: (v & 0x80000001) == 1. GDSC screen ON: (v & 0x80000001) == 0x80000000.
 * Pattern: drivers/garnet-smemprobe (MmMapIoSpaceEx READONLY). */
#include <ntddk.h>

#define GPUCC_READ CTL_CODE(FILE_DEVICE_UNKNOWN, 0x803, METHOD_BUFFERED, FILE_READ_DATA)
#define PAGE_SZ 0x1000u
#define GCC_PAGE 0x181000ULL
#define GPUCC_PAGE 0x3d99000ULL
#define SMMU_PAGE 0x3da0000ULL
#define NTARGET 13u

enum { SCREEN_BRANCH, SCREEN_GDSC, SCREEN_HW, SCREEN_IDR0, SCREEN_IDR1, SCREEN_IDR2, SCREEN_IDR7, SCREEN_NONE };
typedef struct { ULONGLONG page; ULONG off; ULONG screen; } TARGET;
static const TARGET targets[NTARGET] = {
    {GCC_PAGE, 0x004, SCREEN_BRANCH},   /* 0x181004 GCC_GPU_CFG_AHB */
    {GPUCC_PAGE, 0x108, SCREEN_GDSC},   /* 0x3d99108 CX GDSCR */
    {GPUCC_PAGE, 0x53c, SCREEN_HW},     /* 0x3d9953c CX HW_STATUS */
    {GPUCC_PAGE, 0x13c, SCREEN_BRANCH}, /* 0x3d9913c CX_GMU_CBCR */
    {GPUCC_PAGE, 0x11c, SCREEN_NONE},   /* 0x3d9911c GPU_CC_AHB_CBCR */
    {GPUCC_PAGE, 0x148, SCREEN_NONE},   /* 0x3d99148 HUB_CX_INT_CBCR */
    {GCC_PAGE, 0x010, SCREEN_NONE},     /* 0x181010 GCC_GPU_MEMNOC_GFX */
    {GCC_PAGE, 0x018, SCREEN_NONE},     /* 0x181018 GCC_GPU_SNOC_DVM_GFX */
    {SMMU_PAGE, 0x020, SCREEN_IDR0},    /* 0x3da0020 GPU SMMU sIDR0 (only after all gates) */
    {SMMU_PAGE, 0x024, SCREEN_IDR1},    /* 0x3da0024 sIDR1 */
    {SMMU_PAGE, 0x028, SCREEN_IDR2},    /* 0x3da0028 sIDR2 */
    {SMMU_PAGE, 0x03c, SCREEN_IDR7},    /* 0x3da003c sIDR7 */
    {SMMU_PAGE, 0x000, SCREEN_NONE},    /* 0x3da0000 sCR0 */
};
/* stop: index of first target that failed/was not read (NTARGET = all read);
 * reason: 0 ok, 1 map fail, 2 unstable, 3 all-ones, 4 screen off. */
typedef struct { ULONG value[NTARGET]; ULONG stop, reason; } GPUCC_REPLY;
C_ASSERT(sizeof(GPUCC_REPLY) == 60);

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
    default: return TRUE;
    }
}
static VOID run(GPUCC_REPLY *r) {
    PVOID gcc, gpucc, smmu = NULL;
    PHYSICAL_ADDRESS a;
    ULONG i;
    RtlZeroMemory(r, sizeof(*r));
    a.QuadPart = GCC_PAGE;
    gcc = MmMapIoSpaceEx(a, PAGE_SZ, PAGE_READONLY);
    a.QuadPart = GPUCC_PAGE;
    gpucc = MmMapIoSpaceEx(a, PAGE_SZ, PAGE_READONLY);
    r->stop = NTARGET;
    for (i = 0; i < NTARGET; i++) {
        PUCHAR base;
        if (targets[i].page == SMMU_PAGE && !smmu) {
            a.QuadPart = SMMU_PAGE;
            smmu = MmMapIoSpaceEx(a, PAGE_SZ, PAGE_READONLY);
        }
        base = (PUCHAR)(targets[i].page == GCC_PAGE ? gcc : targets[i].page == GPUCC_PAGE ? gpucc : smmu);
        ULONG v0, v1;
        if (!base) { r->stop = i; r->reason = 1; break; }
        v0 = READ_REGISTER_ULONG((volatile ULONG *)(base + targets[i].off));
        v1 = READ_REGISTER_ULONG((volatile ULONG *)(base + targets[i].off));
        r->value[i] = v1;
        if (v0 != v1) { r->stop = i; r->reason = 2; break; }
        if (v1 == 0xFFFFFFFFu) { r->stop = i; r->reason = 3; break; }
        if (!screen_ok(targets[i].screen, v1)) { r->stop = i; r->reason = 4; break; }
    }
    if (smmu) MmUnmapIoSpace(smmu, PAGE_SZ);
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
