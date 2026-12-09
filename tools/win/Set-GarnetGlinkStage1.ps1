# Stage-1 only. Run elevated after qcglink8280.inf is installed, then reboot.
# No Qualcomm file or catalog is modified. G57 observed: omitting TZ_WONCE_*
# G58 OBSERVED (2026-11-29): UEFI MmioRead 0x01FD4000 = 0x0000000080AFF320 = SMEM SIII target-info header (found in G57 dump) → TZ_WONCE_PA confirmed.
# makes qcGLINK fail DevicePrepareHardware with STATUS_OBJECT_NAME_NOT_FOUND.
[CmdletBinding(SupportsShouldProcess)]
param(
    [switch]$Apply,
    # 0x01FD4000/8 is inside the DT/UEFI-mapped non-secure TCSR aperture, but
    # it is the legacy smem_targ_info_reg candidate; its parrot contents remain
    # INFERRED. Explicit acknowledgement is required before it is written.
    [switch]$AllowInferredTzOnce
)

$p = 'HKLM:\SYSTEM\CurrentControlSet\Services\qcGLINK\Parameters'
if (-not (Test-Path $p)) {
    throw "qcGLINK service Parameters not found. Install qcglink8280.inf first."
}
if (-not $Apply) {
    throw 'Dry guard: inspect with -Apply -AllowInferredTzOnce -WhatIf; write only with -Apply -AllowInferredTzOnce.'
}
if (-not $AllowInferredTzOnce) {
    throw 'Refusing inferred TZ-once mapping. Re-run only with -Apply -AllowInferredTzOnce.'
}

function Set-Dword([string]$Name, [UInt32]$Value) {
    if ($PSCmdlet.ShouldProcess("$p\$Name", ('set 0x{0:X8}' -f $Value))) {
        New-ItemProperty -Path $p -Name $Name -PropertyType DWord -Value $Value -Force | Out-Null
    }
}
function Remove-Value([string]$Name) {
    if ((Get-ItemProperty -Path $p -Name $Name -ErrorAction SilentlyContinue) -and
        $PSCmdlet.ShouldProcess("$p\$Name", 'remove unknown donor MMIO value')) {
        Remove-ItemProperty -Path $p -Name $Name -Force
    }
}

# OBSERVED: garnet DT/UEFI MemoryMapLib.
Set-Dword HWMutexReg_PA   0x01F40000
Set-Dword HWMutexReg_Size 0x00020000
# INFERRED: IPCC base + APSS register offset; retained from G57 profile.
Set-Dword IPC_REGISTER_PA 0x0ED1800C # INFERRED: IPCC base + APSS register offset.
Set-Dword IPC_REGISTER_Size 0x00000004

# INFERRED but bounded: qcGLINK maps this 8-byte region, reads its UINT64,
# then maps a 24-byte SIII target-info header. 0x01FD4000 lies within garnet's
# UEFI-mapped TCSR 0x01FC0000..0x01FEFFFF; its actual contents are unverified.
Set-Dword TZ_WONCE_PA   0x01FD4000
Set-Dword TZ_WONCE_Size 0x00000008

# OBSERVED: RPM_MSG_RAM strings are absent from qcglink8280.sys; this is stale
# INF data. Garnet DT supplies no equivalent. Never substitute AOP/RPMH MMIO.
'RPM_MSG_RAM_PA','RPM_MSG_RAM_Size' | ForEach-Object { Remove-Value $_ }

$s = Join-Path $p 'SMP2P_interrupts'
New-Item -Path $s -Force | Out-Null
Set-Dword 'Version' 1
New-ItemProperty -Path $s -Name NumSmp2pInterrupts -PropertyType DWord -Value 1 -Force | Out-Null
$s0 = Join-Path $s '0'
New-Item -Path $s0 -Force | Out-Null
@{ Host = 2; Processor = 3; irq = 2; Reserved = 0 }.GetEnumerator() | ForEach-Object {
    New-ItemProperty -Path $s0 -Name $_.Key -PropertyType DWord -Value $_.Value -Force | Out-Null
}

Write-Host 'Stage-1 GLINK registry written. Reboot before starting/testing qcGLINK.'
