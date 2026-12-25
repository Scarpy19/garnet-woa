# WHEA RAM-dump method

Tool doc for `tools/whea_from_dump.py` (dump/capture analysis procedure — keep for future dump analysis).

## Scope

`tools/whea_from_dump.py` reads a completed Qualcomm full RAM dump locally,
through read-only `mmap`. It does not contact a device, write a dump, upload
data, or read MMIO. Its high-DDR PE search is bounded to 64 MiB per mapped
region by default; WHEA records are capped at 64 KiB.

It targets Windows 11 ARM64 build 22631.2715 and resolves the exact kernel
public symbols from its matching Microsoft PDB. The tool uses
`llvm-pdbutil --publics`; obtain the PDB only from `msdl.microsoft.com`.
For the known `ntkrnlmp.pdb` RSDS
`7A245C55-B380-53FE-370F-D9643AD7FE5A`, age 1, it can use the documented
RVA fallback if the local PDB is absent. Other builds, including 25H2, require `--pdb`.

## Use

```sh
python3 -I tools/whea_from_dump.py /path/to/ramdump \
  --pdb downloads/symbols/ntkrnlmp-7A245C55B38053FE370FD9643AD7FE5A1.pdb
```

The tool finds `ntoskrnl`, uses the retained `KiInitialProcess` directory-base
only as a bootstrap candidate, then performs every kernel-data read through a
4 KiB, four-level, 48-bit high-VA (TTBR1-style) walk. It rejects the candidate
unless it maps the kernel PE base, self-agrees through the virtual
`KiInitialProcess.DirectoryTableBase`, has a plausible `NtBuildNumber`, has
`KeNumberProcessors=8`, and all eight `KiProcessorBlock` entries lead to
numbered PRCBs with non-null current threads. It then reads
`KiBugCheckData` (code plus four parameters). For code `0x124`, it follows
parameter 2 and decodes the CPER/WHEA header and bounded section descriptors.
It recognizes ARM processor, generic processor, and platform-memory sections.

The ARM section prints MPIDR and each `ARM_PROCESSOR_ERROR_INFO`, including
cache/TLB/bus type, flags, error information, virtual fault address and
physical fault address. The MPIDR low affinity byte selects the corresponding
`KiProcessorBlock` entry. The tool prints that PRCB/current thread and
bounded kernel-stack address candidates as `module+offset`; module bases,
including `qcspmi8380.sys`, come from `PsLoadedModuleList`.

## Interpretation limits

The candidate page table is not a captured TTBR. Stack candidates are return
address-looking words, not a validated unwind or live PC. Retained RAM can be
stale after reset: all-zero `KiBugCheckData` does not disprove a visible BSOD.
An ARM bus error and a physical address are evidence to investigate, not proof
that a driver instruction, protected range, or external abort caused the
bugcheck.

## Reference validation (UNVERIFIED)

The following prior result on `dumps/ramdump_dsm32bsod_a8371317_20261126_001233` (bin files archived: `dumps/ARCHIVED-20261208-closed-dumps.tar.xz`; md/txt loose) is
**UNVERIFIED**: the full dump (8.1 G) is kept as the forced-BSOD baseline (user decision
2026-11-29; an earlier note said trimmed — wrong), but this replay was not re-run. The tool found `ntoskrnl` at
PA `0x800000000`, VA `0xfffff80144a00000`, with the expected RSDS identity.
It derived root `0x806ea000`, which maps that VA back to the PE PA, and located
`KiBugCheckData` at PA `0x800cfdc60`. The validated translation still reads
all five qwords as zero, so the tool correctly reported that no WHEA record
could be followed. This forced
crashdump is a different boot/cause and does not validate WHEA decoding on a
real `0x124` record.
