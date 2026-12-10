# Third-party notices

Project-authored material is MIT licensed; third-party material retains its
own copyright and license terms. In particular, UEFI patches that modify
BSD-2-Clause-Patent Mu files inherit the upstream license for those
modifications; consult the upstream file headers and license texts. The MIT
license does not replace those terms.

## Firmware inputs

[Project-Silicium Mu-Silicium](https://github.com/Project-Silicium/Mu-Silicium)
is pinned to `6b3d90b79e191e08171bfedd3980234a7e49d340`. Its direct
submodules at that revision are:

| Submodule | Commit |
|---|---|
| Binaries | `9f4dbfd7d61acdae69fd5bb48720ce7e53711e25` |
| Common/Mu | `566cf5c8c2c8adf8e1a337ced1d147bc6246856f` |
| Common/Mu_OEM_Sample | `9292f9254adb94c5e5bb09a370b9662fcd66a953` |
| Mu_Basecore | `42d6d889f7c1f27e3226b44074b8a0ffe21cd988` |
| Silicium-ACPI | `f50bc115dccdea12e44efb550fd783d1daafc739` |
| Silicon/Silicium/OpensslPkg/Library/OpensslLib/openssl | `67b5686b4419b4cb8caa502711c41815f5279751` |

The pinned repositories specify further nested submodules and their respective
licenses. Setup initializes these recursively at their recorded commits; consult
their license files and notices. Upstream binary components may have separate
terms; this repository does not grant rights to them.

`uefi/acpi/DSDT.usb5.dsl` is a project-authored reconstruction informed by the
Android device tree and similar-SoC Silicium-ACPI examples at pinned commit
`f50bc115dccdea12e44efb550fd783d1daafc739`; it contains no copied Qualcomm or
Xiaomi table text. Its Intel ACPICA disassembler banner is generated metadata.

## Driver and diagnostic sources

[FT3683Touch donor](drivers/ft3683touch/NOTICE.md): the driver derives from
`qaz6750/FT3658-Touch` and its MIT-licensed lineage. Copyright attribution and
license details are in that notice; project-authored modifications remain
separate.

[WOA-Project Qualcomm-Reference-Drivers](https://github.com/WOA-Project/Qualcomm-Reference-Drivers)
commit `ad6e472836d40d6ba81855e57bbd3c7c0522735f` is the identified
source for several Qualcomm driver packages. These are third-party proprietary
inputs, not MIT-licensed by this project and not distributed here. Source
identification does not grant redistribution rights; see
[provenance](docs/informes/QC_DRIVER_PROVENANCE.md).

[Project-Aloha windows_silicon_qcom_yupik](https://github.com/Project-Aloha/windows_silicon_qcom_yupik)
commit `7fb2696f2337d3fa49a6bfd1adc526aa4cc2ebd4` is the source of the
Qualcomm GLINK `qcglink7280.sys` that the driver kit downloads and patches
locally. It is a third-party proprietary input, not distributed here.

## Vendor fragments

`tools/qc-drivers/recipes.json` quotes lines of Qualcomm INF files (needed to
locate and edit them), and `uefi/patches/Binaries/0001-pil-config.patch`
carries context lines of the vendor `uefipil.cfg` from Mu-Silicium Binaries.
These minimal fragments are included for interoperability only, remain the
property of their copyright holders and are not covered by the MIT license.

[qdl](https://github.com/linux-msm/qdl) is used for diagnostics with an audited
local build. It is an external tool subject to its own upstream license and is
not distributed here.

Windows, Qualcomm and Xiaomi are trademarks of their respective owners. This
project is not affiliated with or endorsed by them.
