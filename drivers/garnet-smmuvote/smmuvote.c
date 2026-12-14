/* Garnet GPU_CC HLOS1 GPU SMMU vote test (first GPU write; user-approved 2026-12-14, GPU.md section 12).
 * Register 0x3d97000 (gpucc-parrot.c gpu_cc_hlos1_vote_gpu_smmu_clk): bit0 vote, bit31 CLK_OFF.
 * One IOCTL: read; abort unless exactly 0x80000000 (stage-H state); set bit0 (RMW);
 * poll CLK_OFF->0 up to 2 ms; clear bit0 (always, restoring the read value); poll up to 2 ms
 * (BRANCH_HALT_VOTED: other voters may keep it on, so no expectation); report.
 * No other register is written. Never touches GPU-SMMU pages (0x3da0000+). */
#include <ntddk.h>

#define VOTE_IOCTL CTL_CODE(FILE_DEVICE_UNKNOWN, 0x803, METHOD_BUFFERED, FILE_READ_DATA)
#define VOTE_PA 0x3d97000ULL
#define PAGE_SZ 0x1000u
#define POLLS 200u /* x 10 us */

/* status: 0 ok, 1 map fail, 2 unexpected initial value (no write), 3 CLK_OFF stayed 1 with vote */
typedef struct { ULONG before, on, on_polls, off, off_polls, status; } VOTE_REPLY;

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
