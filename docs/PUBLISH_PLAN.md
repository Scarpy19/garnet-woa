# Publication plan (Step 9)

Order and rationale are owned by the ADRs: `docs/adr/0001-single-public-repo.md`, `0002-uefi-patch-series.md`, `0003-reproducible-driver-kit.md`.

Step 9 order (user decision):

1. Publish v1 before GPU work (done 2026-12-10; GPU work since then: `GPU.md`).
2. Single public repo `garnet-woa`: UEFI patch series, docs and scripts.
3. Driver kit as commit 2.
4. GPU driver later, after v1.

Before any push: run `python3 -I tools/pc/privacy_check.py $(git ls-files -co --exclude-standard)` across the full candidate set, review `uefi/export.sh` DIAG exclusions, and get user approval. No push, upload or external contact without it.

The earlier fork-based draft and its file list are superseded.
