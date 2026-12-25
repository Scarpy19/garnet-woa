/* Host-only PAS mocks. Run each mode in a fresh process. Never touches a phone. */
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <openssl/sha.h>
#include "../../sources/Mu-Silicium-v4.1/Platforms/Xiaomi/garnetPkg/Drivers/GarnetWpssDeferDxe/WpssPrepare.c"

EFI_BOOT_SERVICES *gBS;
EFI_GUID gQcomScmProtocolGuid;
static const char *Mode;
static unsigned Calls;
static unsigned Cleans;
static QCOM_SCM_PROTOCOL Scm;
static VOID *Metadata;

VOID *EFIAPI CopyMem (VOID *D, CONST VOID *S, UINTN N) { return memcpy (D,S,N); }
VOID *EFIAPI ZeroMem (VOID *D, UINTN N) { return memset (D,0,N); }
INTN EFIAPI CompareMem (CONST VOID *A, CONST VOID *B, UINTN N) { return memcmp (A,B,N); }
BOOLEAN EFIAPI Sha256HashAll (CONST VOID *Data, UINTN N, UINT8 *Hash) {
  return SHA256 (Data,N,Hash) != NULL;
}
VOID *EFIAPI WriteBackDataCacheRange (VOID *Address, UINTN Size) {
  assert (Address && Size); Cleans++; return Address;
}
EFI_STATUS EFIAPI GetSectionFromAnyFv (
  CONST EFI_GUID *Guid, EFI_SECTION_TYPE Type, UINTN Instance, VOID **Buffer, UINTN *Size
  ) {
  assert (memcmp (Guid,&mFirmware,sizeof (*Guid)) == 0 && Type == EFI_SECTION_RAW && Instance < 2);
  const char *Path = Instance ? "collect/wifi/2026-12-08-g71-wpss/wpss.mbn" :
                               "collect/wifi/2026-12-08-g71-wpss/wpss.mdt";
  FILE *File = fopen (Path,"rb"); assert (File);
  fseek (File,0,SEEK_END); *Size = ftell (File); rewind (File);
  *Buffer = malloc (*Size); assert (*Buffer);
  assert (fread (*Buffer,1,*Size,File) == *Size); fclose (File);
  if ((!strcmp (Mode,"badmdt") && Instance == 0) ||
      (!strcmp (Mode,"badmbn") && Instance == 1)) { ((UINT8 *)*Buffer)[100] ^= 1; }
  return EFI_SUCCESS;
}
static EFI_STATUS EFIAPI Pool (EFI_MEMORY_TYPE Type, UINTN Size, VOID **Buffer) {
  assert (Type == EfiBootServicesData); *Buffer = malloc (Size);
  return *Buffer ? EFI_SUCCESS : EFI_OUT_OF_RESOURCES;
}
static EFI_STATUS EFIAPI Free (VOID *Buffer) { free (Buffer); return EFI_SUCCESS; }
static EFI_STATUS EFIAPI Pages (
  EFI_ALLOCATE_TYPE Type, EFI_MEMORY_TYPE MemoryType, UINTN Count, EFI_PHYSICAL_ADDRESS *Address
  ) {
  assert (Type == AllocateMaxAddress && MemoryType == EfiRuntimeServicesData && Count == 2);
  Metadata = mmap (NULL,Count*4096,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANONYMOUS|MAP_32BIT,-1,0);
  assert (Metadata != MAP_FAILED && (UINTN)Metadata < *Address);
  *Address = (UINTN)Metadata; return EFI_SUCCESS;
}
static EFI_STATUS EFIAPI Map (
  UINTN *Size, EFI_MEMORY_DESCRIPTOR *Buffer, UINTN *Key, UINTN *Stride, UINT32 *Version
  ) {
  *Stride = sizeof (*Buffer); *Version = 1; *Key = 1;
  if (Buffer == NULL || *Size < sizeof (*Buffer)) { *Size = sizeof (*Buffer); return EFI_BUFFER_TOO_SMALL; }
  *Size = sizeof (*Buffer); memset (Buffer,0,*Size);
  Buffer->Type = !strcmp (Mode,"unreserved") ? EfiConventionalMemory : EfiReservedMemoryType;
  Buffer->PhysicalStart = WPSS_BASE; Buffer->NumberOfPages = WPSS_SIZE/4096;
  return EFI_SUCCESS;
}
static EFI_STATUS EFIAPI Locate (EFI_GUID *Guid, VOID *Registration, VOID **Interface) {
  assert (Guid == &gQcomScmProtocolGuid); *Interface = &Scm; return EFI_SUCCESS;
}
static EFI_STATUS EFIAPI Sip (
  QCOM_SCM_PROTOCOL *This, UINT32 Id, UINT32 Param, UINT64 Args[10], UINT64 Results[4]
  ) {
  assert (This == &Scm && Args[0] == 6);
  assert ((Calls == 0 && Id == 0x42000201 && Param == 0x82 && Args[1] == (UINTN)Metadata) ||
          (Calls == 1 && Id == 0x42000202 && Param == 3 && Args[1] == WPSS_BASE && Args[2] == WPSS_SIZE));
  assert (((UINT8 *)(UINTN)WPSS_BASE)[0] == 0xa5); // No segment copy before both PAS calls.
  Calls++; Results[0] = 1; Results[1] = 0;
  if (!strcmp (Mode,"initfail") && Calls == 1) { Results[1] = (UINT64)-7; }
  if (!strcmp (Mode,"memfail") && Calls == 2) { Results[1] = (UINT64)-8; }
  if (!strcmp (Mode,"transportfail") && Calls == 1) { return EFI_DEVICE_ERROR; }
  return EFI_SUCCESS;
}
int main (int argc, char **argv) {
  assert (argc == 2); Mode = argv[1];
  EFI_BOOT_SERVICES Bs = { 0 };
  Bs.GetMemoryMap = Map; Bs.AllocatePool = Pool; Bs.FreePool = Free;
  Bs.AllocatePages = Pages; Bs.LocateProtocol = Locate; gBS = &Bs;
  Scm.Revision = 0x40001; Scm.ScmSipSysCall = Sip;
  VOID *Window = mmap ((VOID *)(UINTN)WPSS_BASE,WPSS_SIZE,PROT_READ|PROT_WRITE,
                      MAP_PRIVATE|MAP_ANONYMOUS|MAP_FIXED_NOREPLACE,-1,0);
  assert (Window != MAP_FAILED); memset (Window,0xa5,WPSS_SIZE);
  WPSS_STATUS Report = { 2,0,0,EFI_NOT_STARTED,EFI_NOT_STARTED,EFI_NOT_STARTED,-1,-1,0 };
  EFI_STATUS Status = WpssPrepare (&Report);
  if (!strcmp (Mode,"ok")) {
    assert (Status == EFI_SUCCESS && Calls == 2 && Cleans == 10 && Report.State == WPSS_PREPARED);
    assert (Report.InitStatus == 0 && Report.MemStatus == 0 && Report.InitPas == 0 && Report.MemPas == 0);
    VOID *Mdt; VOID *Mbn; UINTN MdtSize,MbnSize; Elf32_Phdr Phdr[11];
    GetSectionFromAnyFv (&mFirmware,EFI_SECTION_RAW,0,&Mdt,&MdtSize);
    GetSectionFromAnyFv (&mFirmware,EFI_SECTION_RAW,1,&Mbn,&MbnSize);
    assert (ValidateImage (Mdt,MdtSize,Mbn,MbnSize,Phdr) == EFI_SUCCESS);
    for (unsigned I=1; I<10; I++) {
      UINT8 *D = (VOID *)(UINTN)Phdr[I].p_paddr;
      assert (!memcmp (D,(UINT8 *)Mbn+Phdr[I].p_offset,Phdr[I].p_filesz));
      for (UINTN J=Phdr[I].p_filesz; J<Phdr[I].p_memsz; J++) { assert (D[J] == 0); }
    }
    assert (((UINT8 *)(UINTN)0x85380000)[0] == 0xa5); // Gap preserved.
    assert (!memcmp (Metadata,Mdt,MdtSize)); free (Mdt); free (Mbn);
  } else {
    assert (EFI_ERROR (Status) && Report.State == WPSS_FAILED);
    unsigned Expected = !strcmp (Mode,"memfail") ? 2 :
                        (!strcmp (Mode,"initfail") || !strcmp (Mode,"transportfail")) ? 1 : 0;
    assert (Calls == Expected);
    for (UINTN I=0; I<WPSS_SIZE; I++) { assert (((UINT8 *)Window)[I] == 0xa5); }
  }
  assert (WpssPrepare (&Report) == EFI_ALREADY_STARTED);
  printf ("G74 %s PASS (SCM calls=%u; never AUTH)\n",Mode,Calls);
  return 0;
}
