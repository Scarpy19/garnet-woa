# Garnet UEFI series

The series carries the G107 recipe, the current verified image ([status](../docs/STATUS.md)). Base G98: clean Wi-Fi recipe plus open-source xHCI host (G89: DMA bounce, xHCI MMIO window fix) and hub enumeration fixes 0007–0020 (PR #1 + follow-ups, garnet HS PHY tune; `docs/informes/USB_HOST_UEFI.md`). On top of G98: 0021 (injected GIC routine no longer clobbers callee-saved registers; boot-tested on 23H2 only) and 0022 (`HYP Reserved` returned as RAM, +252 MiB); `Mu_Basecore/0021` releases the HS PHY when the ADSP leaves it non-driving (hub plugged after the menu was not detected); `Mu_Basecore/0022` skips SuperSpeed retries (USB 2.0-only port). Byte-for-byte reproduction from a fresh checkout was last checked on G80/G82. G81 GPU diagnostics are excluded. The patches target
Mu-Silicium `6b3d90b79e191e08171bfedd3980234a7e49d340` and its recursively
pinned submodules. See `CLASSIFICATION.md` for the live-tree inventory.

Develop in the live Mu tree. Before a public commit run `uefi/export.sh` and
review the resulting changes. The live tree is DIAG-free, so the default
`--diag none` requires a clean non-DIAG tree; `--diag g81` removes only the
configured G81 fragments from a DIAG-carrying tree.
`export-diag.json` still pins the reviewed clean mixed-file hashes and DIAG tokens.
Review and update it and `CLASSIFICATION.md` when inputs change; unknown
changes fail closed. Export regenerates the series, ACPI sources and small
USB/table reconstruction inputs without distributing proprietary binaries.

On Linux, install the upstream build prerequisites described in Mu-Silicium
`Building.md`, Python dependencies from `pip-requirements.txt`, and ACPICA
`iasl` version 20251212. Use a virtual environment with those dependencies.

```bash
./uefi/setup.sh /path/to/new-checkout
python3 -m venv /path/to/venv
/path/to/venv/bin/pip install -r /path/to/new-checkout/pip-requirements.txt
UEFI_PYTHON=/path/to/venv/bin/python ./uefi/build.sh /path/to/new-checkout
```

Setup refuses an existing destination, applies the series, checks the upstream
USB binary hash and verifies the compiled DSDT hash (not the other compiled
tables); it reconstructs the host-mode edits (xHCI MMIO window, from G89) locally. It never
distributes a patched Qualcomm executable. It compiles `DSDT.usb5.dsl` and
the other table sources, verifies their hashes, and installs them through
`Silicium-ACPI/Platforms/Xiaomi/garnet/AcpiTables.inf`. DSDT is a project-authored
small-table reconstruction informed by the Android device tree and the pinned
Silicium-ACPI examples for similar Qualcomm SoCs; no Qualcomm DSDT text is
copied. APIC is derived by a
checked delta from the pinned Kona table; FACP is identical to Kona.

Output: `Mu-garnet.img` in the checkout. RAM boot only; do not flash. This
firmware keeps emulated UEFI NV variables enabled and does not use Qualcomm
VariableDxe. Wi-Fi additionally requires the corresponding Windows drivers and
configuration; firmware alone does not establish Wi-Fi functionality.

The historical clean verification build (G80) used a private mount namespace to present the
checkout at the G80 build path: debug paths are embedded in DEBUG binaries.
Its complete FV and linked BDS/KEP EFI matched G80 byte-for-byte; the overall
boot image differed because build-time data and gzip metadata are not fixed.
G80 used the Qualcomm (stock binary) XhciDxe (`708007cf…`); the Mu XhciDxe
in this series applies from G89.
Do not assume another build is identical without checking it.
