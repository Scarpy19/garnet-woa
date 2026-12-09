# Garnet Windows-on-ARM Project

Terms for the Garnet Windows-on-ARM port and its documented build, test, and publication work.

## Language

### Images and recipes

**Image**:
The bootable UEFI image `Mu-garnet-gNN.img`, identified by its **Image number**. Prose writes "G80"; filenames write "gNN".
_Avoid_: image for the **Windows USB** or a **Partition image**

**Image number**:
The gNN/G80 label of an **Image**.
_Avoid_: generation, version

**Recipe**:
The firmware-only change set (patch series on Mu-Silicium: UEFI, ACPI, **KEP**) that defines a **Clean image**.

**Clean image**:
An **Image** built from the **Recipe** only.

**DIAG image**:
An **Image** built from the **Recipe** plus exactly one diagnostic variable, for an approved test.

**Driver set**:
The Windows-side installed driver packages and their versions; not part of the **Recipe**.

**Windows USB**:
The Windows 11 ARM64 installation on the external USB drive, booted from an **Image**.
_Avoid_: image, Windows image

**Partition image**:
A file image of an Android partition or storage region.
_Avoid_: image

### Network

**Remote link**:
A network path to the running Windows system; variants are BT link, Wi-Fi link and ESP link.
_Avoid_: link

**GLINK**:
The Qualcomm IPC transport between processors.
_Avoid_: link

### Storage safety

**Stock-like UFS write**:
A UFS write limited to behavior equivalent to stock UEFI activity, without modifying Android storage or persistent device state.

### Evidence

**Capture**:
The act of pulling a RAM dump from the device via Sahara/qdl.
_Avoid_: capture for evidence that is not a dump

**Dump**:
The result of a **Capture**, retained for a specific diagnostic question.

**Log**:
Any evidence other than a **Dump**: LOGFS text, Windows events, UART output.

**Per-boot log**:
The append-only **Log** of image boots and changes, with concise outcomes and references to detailed evidence.

### Documentation

**Owner doc**:
The single authoritative document for a topic's maintained facts; other documents link to it rather than duplicate those facts.

### Windows drivers

**Test-signed driver**:
A driver package signed for installation under the project's Windows test-signing setup.

**Patched Qualcomm driver**:
A Qualcomm-origin driver binary modified for project use by a documented patching process.

**Driver kit**:
A reproducible set of inputs and instructions for obtaining, preparing, and installing a driver package.

**ImagePath swap**:
A controlled change to the driver image path used for a boot-time driver test, with a means to restore the prior path.
