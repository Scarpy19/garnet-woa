# Documentation process

How to write, curate and archive project docs. Applies to every session and to `/organizar-proyecto`.
Goal: the next session loads **adequate, not excessive** context, and no fact is lost irrecoverably.

## 1. Layers (read order; each layer points down, never duplicates)
| Layer | File | Holds | Size target |
|---|---|---|---|
| Rules | `AGENTS.md` | prohibitions, workflow, build/deploy, capture summary, lessons | ≤8 KB |
| Entry | `README.md` (root) | read order only | ≤10 lines |
| Map | `docs/INDEX.md` | live docs + ≤2-line summary each | ≤8 KB |
| State | `docs/STATUS.md` | images, working/in-progress, next step, user decisions | ≤5 KB |
| Evidence log | `the per-boot image history` | per-boot results (append-only history) | — |
| Topic docs | `docs/informes/<TOPIC>.md` | verified facts per subsystem | ≤8 KB each |
| Guides | `docs/REPLICATION_GUIDE.md`, `docs/archive/GOAL_HISTORY.md` | procedure / closed-phase record | — |
| Archived topics | `docs/archive/informes/*.md`, `docs/archive/GOAL_HISTORY.md` | closed topics, plain md; read only when cited | — |
| Archive | `docs/archive/*.tar.xz` + `docs/archive/INDEX.md` | originals, summaries | load on demand |
| Knowledge | OpenChamber notes/todos/plan | resume pointers, rules digest, plan | short; link, don't copy |

A fact lives in exactly one place (its owner); others link to it. State changes → `STATUS.md` + per-boot log only.

## 2. Writing rules
- Token-efficient English (user talks Spanish; docs never). Tables/bullets over prose. Keep addresses, hashes, RVAs, GUIDs, paths, decisions.
- Label claims OBSERVED / INFERRED / UNKNOWN; cite evidence (`path:line`, boot tag, dump dir). Never mix boots.
- Corrected facts only; a superseded claim gets at most one line "superseded by X (evidence)".
- One topic doc per subsystem (touch/SPI, PEP/minipep, PMIC/SPMI/buttons, Android facts, dump/forensics, toolchain, safety). New investigation → add a section to the topic doc, not a new file, unless it is a new subsystem.
- Per-boot log: append, never rewrite history; fix language/typos only.
- Dumps are private: cite paths and offsets, never copy dump contents beyond what a finding needs.

## 3. Curation procedure (safe order)
1. **Snapshot first.** Before any rewrite/merge/delete: archive docs (excluding `docs/archive`), `AGENTS.md`, the root entry page, and driver `INSTALL.md` files; `xz -t`; record sha256 in `docs/archive/INDEX.md`. Git tracks only the public allowlist (ADR 0001); private docs/files still need snapshots.
2. **Classify** each doc: KEEP (needed now/next or unique reusable facts) · MERGE (overlaps a topic doc) · ARCHIVE (closed, contributed) · DELETE (never contributed; duplicate/empty). Uncertain → ask the user.
3. **Verify before rewriting.** Check claims against ground truth, in priority: source/ACPI/driver code → per-boot log → `STATUS.md` → file hashes. Findings list: `file:line | WRONG|STALE|CONTRADICTS|DEADREF|DUP | claim | evidence`.
4. **Rewrite/merge** from the verified list: fix WRONG/STALE, resolve CONTRADICTS to the evidenced value, merge DUPs into the owner doc.
5. **Diff check.** For every rewritten/merged doc, extract identifiers (hex `0x…`, hashes, GUIDs, `path:`/file names, boot tags) from snapshot vs new; every identifier dropped must be either intentionally dropped (wrong/superseded) or present in another live doc. Script: `tools/docs_ident_diff.py <old_dir> <new_dir>`.
6. **Archive** originals of ARCHIVE/MERGE items into `docs/archive/<date>-<tag>.tar.xz` (`xz -t`, list count) → only then delete them. Add ≤2-line summaries to `docs/archive/INDEX.md`.
7. **References.** Grep live docs for every removed name; repoint to the owner doc. Historical log may keep old names (the archive rule in `AGENTS.md` resolves them).
8. **Indexes + Knowledge.** Regenerate `docs/INDEX.md`; update Knowledge notes that cite moved docs; check for duplicated/conflicting rules (model policy, writes, pauses, capture type) across `AGENTS.md`, Knowledge, plan, guides.
9. **Workspace.** Scratch/draft dirs of finished analyses → `collect/<date>-workdirs.tar.xz` (0600, private) then delete; user-provided PDFs → `docs/refs/`; build logs kept only for images still on disk.

## 4. Subagents for curation
- Verification/inventory/diff (mechanical): free OpenCode models (`opencode/subq-savant-1.4-free`, `opencode/deepseek-v4.1-flash-free`).
- Merging/rewriting facts that land, hard judgement: GPT (`openai/gpt-6.1-terra`) after checking quota (OpenChamber usage).
- Claude models only with explicit user permission.
- Prompts carry: file list, ground-truth sources, known corrected facts, output format, "do not edit outside your files". Never let a subagent delete or move files; the parent does it after snapshot.
- Parent reviews every subagent result (spot-check identifiers, language) before archiving.

## 5. Archive inventory
See `docs/archive/INDEX.md` (tarballs + sha256 + per-file summaries). Workspace tarballs: `collect/2026-11-28-workdirs.tar.xz` (sha256 `875caf2e…`: scratch_*, drafts/, obsolete build logs).
