# Reproducible driver kit without redistributed Qualcomm payloads

Status: Accepted. Implementation: [`tools/qc-drivers/`](../../tools/qc-drivers/) and [user guide](../DRIVER_KIT.md).

Do not redistribute Qualcomm binaries, firmware, or INF text. Provide a reproducible driver kit that downloads pinned originals from WOA-Project, with an official-source fallback, applies scripted patches, and obtains BDF/NVM data read-only from the user's own phone. This respects licensing constraints. Considered alternative: ship patched driver packages.
