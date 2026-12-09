/* Runtime plumbing regression (G75 ABI); compile with MdePkg Include + Include/AArch64,
 * -fshort-wchar -ffunction-sections -fdata-sections -Wl,--gc-sections. */
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "../../sources/Mu-Silicium-v4.1/Platforms/Xiaomi/garnetPkg/Drivers/GarnetWpssDeferDxe/GarnetWpssDeferDxe.c"

EFI_RUNTIME_SERVICES *gRT;
EFI_BOOT_SERVICES *gBS;
static unsigned Calls;
static unsigned Conversions;
static unsigned SmcCalls;
static BOOLEAN AtRuntime;
static INT64 SmcResult;
static INT64 PasResult;

VOID *EFIAPI CopyMem (VOID *Destination, CONST VOID *Source, UINTN Length) {
  return memcpy (Destination, Source, Length);
}
VOID *EFIAPI ZeroMem (VOID *Destination, UINTN Length) {
  return memset (Destination, 0, Length);
}
INTN EFIAPI CompareMem (CONST VOID *A, CONST VOID *B, UINTN Length) {
  return memcmp (A, B, Length);
}
BOOLEAN EFIAPI EfiAtRuntime (VOID) { return AtRuntime; }
VOID ArmCallSmc (ARM_SMC_ARGS *Args) {
  UINTN Size = sizeof (mStatus);
  UINT8 Data[sizeof (mStatus)];
  assert (Args->Arg0 == 0x42000205 && Args->Arg1 == 1 && Args->Arg2 == 6);
  assert (Args->Arg3 == 0 && Args->Arg4 == 0 && Args->Arg5 == 0 && Args->Arg6 == 0);
  assert (mStatus.State == WPSS_STARTING && mStatus.StartAttempts == 1);
  assert (DeferGet (mStatusName, &mVendor, NULL, &Size, Data) == EFI_NOT_READY);
  SmcCalls++;
  Args->Arg0 = (UINT32)SmcResult; // Exercise SMCCC's signed 32-bit transport rc.
  Args->Arg1 = (UINT64)PasResult;
}
BOOLEAN EFIAPI CompareGuid (CONST GUID *A, CONST GUID *B) {
  return memcmp (A, B, sizeof (*A)) == 0;
}
UINT32 EFIAPI InterlockedCompareExchange32 (
  volatile UINT32 *Value, UINT32 Compare, UINT32 Exchange
  ) {
  UINT32 Old = *Value;
  if (Old == Compare) { *Value = Exchange; }
  return Old;
}
static EFI_STATUS EFIAPI OriginalSet (
  CHAR16 *Name, EFI_GUID *Guid, UINT32 Attrs, UINTN Size, VOID *Data
  ) {
  Calls++;
  return EFI_DEVICE_ERROR;
}
static EFI_STATUS EFIAPI OriginalGet (
  CHAR16 *Name, EFI_GUID *Guid, UINT32 *Attrs, UINTN *Size, VOID *Data
  ) {
  Calls++;
  return EFI_DEVICE_ERROR;
}
static EFI_STATUS EFIAPI Convert (UINTN Disposition, VOID **Pointer) {
  assert (Disposition == 0 && Pointer != NULL && *Pointer != NULL);
  Conversions++;
  return EFI_SUCCESS;
}
int main (void) {
  UINT32 Command[2] = { 1, PING };
  UINT32 Attrs = 0;
  UINTN Size;
  UINT8 Data[96];
  EFI_GUID Other = { 0 };
  EFI_RUNTIME_SERVICES Runtime = { 0 };
  mOriginalSet = OriginalSet;
  mOriginalGet = OriginalGet;
  Runtime.ConvertPointer = Convert;
  gRT = &Runtime;
  assert (sizeof (mStatus) == 96 && mStatus.Version == 3);
  Size = 0;
  assert (DeferGet (mStatusName, &mVendor, &Attrs, &Size, NULL) == EFI_BUFFER_TOO_SMALL);
  assert (Size == 96);
  assert (DeferGet (mStatusName, &mVendor, &Attrs, &Size, Data) == EFI_SUCCESS);
  assert (Attrs == 6 && mStatus.Counter == 0 && mStatus.State == 0);
  assert (DeferGet (mStatusName, &mVendor, NULL, NULL, Data) == EFI_INVALID_PARAMETER);
  assert (DeferGet (mStatusName, &mVendor, NULL, &Size, NULL) == EFI_INVALID_PARAMETER);
  assert (DeferSet (mCommandName, &mVendor, 6, 8, Command) == EFI_INVALID_PARAMETER);
  assert (DeferSet (mCommandName, &mVendor, 0xf, 8, Command) == EFI_INVALID_PARAMETER);
  assert (DeferSet (mCommandName, &mVendor, COMMAND_ATTRS, 0, NULL) == EFI_INVALID_PARAMETER);
  assert (DeferSet (mCommandName, &mVendor, COMMAND_ATTRS, 7, Command) == EFI_INVALID_PARAMETER);
  Command[0] = 2;
  assert (DeferSet (mCommandName, &mVendor, COMMAND_ATTRS, 8, Command) == EFI_INVALID_PARAMETER);
  Command[0] = 1; Command[1] = 0;
  assert (DeferSet (mCommandName, &mVendor, COMMAND_ATTRS, 8, Command) == EFI_INVALID_PARAMETER);
  Command[1] = PING;
  assert (DeferSet (mStatusName, &mVendor, 7, 8, Command) == EFI_WRITE_PROTECTED);
  assert (mStatus.Counter == 0 && Calls == 0);
  assert (DeferSet (mCommandName, &mVendor, COMMAND_ATTRS, 8, Command) == EFI_SUCCESS);
  assert (DeferSet (mCommandName, &mVendor, COMMAND_ATTRS, 8, Command) == EFI_SUCCESS);
  assert (mStatus.Counter == 2 && mStatus.State == 0);
  mStatus.State = WPSS_PREPARED;
  assert (DeferSet (mCommandName, &mVendor, COMMAND_ATTRS, 8, Command) == EFI_SUCCESS);
  assert (mStatus.Counter == 3 && mStatus.State == WPSS_PREPARED);
  assert (DeferGet (mCommandName, &mVendor, NULL, &Size, Data) == EFI_NOT_FOUND);
  mLock = 1;
  assert (DeferGet (mStatusName, &mVendor, NULL, &Size, Data) == EFI_NOT_READY);
  assert (DeferSet (mCommandName, &mVendor, COMMAND_ATTRS, 8, Command) == EFI_NOT_READY);
  mLock = 0;
  mStatus.Counter = MAX_UINT64;
  assert (DeferSet (mCommandName, &mVendor, COMMAND_ATTRS, 8, Command) == EFI_OUT_OF_RESOURCES);
  assert (mLock == 0);
  assert (DeferSet (L"Other", &mVendor, 7, 8, Command) == EFI_DEVICE_ERROR);
  assert (DeferSet (mCommandName, &Other, 7, 8, Command) == EFI_DEVICE_ERROR);
  assert (DeferSet (NULL, NULL, 0, 0, NULL) == EFI_DEVICE_ERROR);
  assert (DeferGet (L"Other", &mVendor, NULL, &Size, Data) == EFI_DEVICE_ERROR);
  assert (DeferGet (NULL, NULL, NULL, NULL, NULL) == EFI_DEVICE_ERROR);
  assert (Calls == 5);
  VirtualAddressChange (NULL, NULL);
  assert (Conversions == 2 && gRT == &Runtime);
  assert (SmcCalls == 0);
  assert (DeferSet (mCommandName, &mVendor, COMMAND_ATTRS, 16, (VOID *)mStartCommand) == EFI_NOT_READY);
  AtRuntime = TRUE;
  assert (DeferSet (mCommandName, &mVendor, COMMAND_ATTRS, 16, (VOID *)mStartCommand) == EFI_NOT_READY);
  assert (mStatus.StartAttempts == 0 && SmcCalls == 0); // Incomplete PREPARE.
  mStatus.PrepareStatus = mStatus.InitStatus = mStatus.MemStatus = 0;
  mStatus.InitPas = mStatus.MemPas = 0; mStatus.MetadataPhysical = 0xfe1a4000;
  UINT8 Bad[16];
  for (unsigned I=0; I<16; I++) {
    memcpy (Bad, mStartCommand, 16); Bad[I] ^= 1;
    assert (DeferSet (mCommandName, &mVendor, COMMAND_ATTRS, 16, Bad) == EFI_INVALID_PARAMETER);
  }
  assert (SmcCalls == 0 && mStatus.StartAttempts == 0);
  for (unsigned I=0; I<6; I++) {
    // White-box reset simulates a separate boot for each return-path test.
    mStatus.State = WPSS_PREPARED; mStatus.StartAttempts = 0;
    SmcResult = I==2 ? -1 : I==3 ? 1 : I==4 ? -2 : 0;
    PasResult = I==1 ? -13 : I==5 ? 1 : 0;
    EFI_STATUS Expected = I==0 ? EFI_SUCCESS : I==2 ? EFI_UNSUPPORTED :
                          I==3 ? EFI_NOT_READY : EFI_DEVICE_ERROR;
    assert (DeferSet (mCommandName, &mVendor, COMMAND_ATTRS, 16, (VOID *)mStartCommand) == Expected);
    assert (SmcCalls == I+1 && mStatus.StartAttempts == 1 && mLock == 0);
    assert (mStatus.StartStatus == Expected && mStatus.StartSmc == SmcResult && mStatus.StartPas == PasResult);
    assert (mStatus.State == (I==0 ? WPSS_STARTED : WPSS_FAILED));
    assert (DeferSet (mCommandName, &mVendor, COMMAND_ATTRS, 16, (VOID *)mStartCommand) == EFI_ALREADY_STARTED);
    assert (SmcCalls == I+1); // Even interrupted/busy transport must not retry.
    Size = sizeof (Data);
    assert (DeferGet (mStatusName, &mVendor, &Attrs, &Size, Data) == EFI_SUCCESS);
    assert (Size == 96 && Attrs == 6);
  }
  puts ("G75 runtime tests PASS: v3 status, exact v2 START, runtime/PREPARE gates, six SMC/PAS outcomes, one-shot/replay, no-forward, lock, VA");
  return 0;
}
