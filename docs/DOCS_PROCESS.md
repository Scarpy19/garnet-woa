# Documentation process

How to write, curate and archive project docs. Applies to every session and to `/organizar-proyecto`.
Goal: the next session loads **adequate, not excessive** context, and no fact is lost irrecoverably.

## 1. Owners (startup order in AGENTS.md)
| Layer | File | Holds | Size target |
|---|---|---|---|
| Rules | `AGENTS.md` | prohibitions, workflow, build/deploy, capture summary, lessons | ≤8 KB |
| Entry | `README.md` (root) | public quick start, essential warnings, links | concise |
| Map | `docs/INDEX.md` | live docs + ≤2-line summary each | ≤8 KB |
| State | `docs/STATUS.md` | images, working/in-progress, next step, user decisions | ≤5 KB |
| Evidence log | `the per-boot image history` | one short entry per image or driver change | — |
| Topic docs | `docs/informes/<TOPIC>.md` | verified facts per subsystem | ≤8 KB each |
| Guides | `docs/INSTALL.md`, `docs/REPLICATION_GUIDE.md` | public installation steps; technical reference and evidence | — |
| Private archive | maintainer archive | originals, historical evidence and snapshot index | load on demand |
| Knowledge | OpenChamber notes/todos/plan | one short resume note, open plans and todos; rules go to `AGENTS.md` | short; link, don't copy |

A fact lives in exactly one place (its owner); others link to it. No build-by-build tables in topic docs: that is the per-boot log.

| Trigger | Write | Not |
|---|---|---|
| Any attempt | per-boot entry; WDDM: `patches/result.py`, which also fills the manifest | plan, STATUS, topic doc |
| Next action or open decision changes | plan Continue: replace the old text, at most 10 lines, no results | STATUS |
| Stable version or work area changes, or a pause | STATUS | — |
| A contract, limit or hazard changes | topic doc, replacing the old claim | build story |
| A user-visible feature starts or stops working | root `README.md` table | — |

## 2. Writing rules
- Concise English except the Spanish roadmap. Keep addresses, hashes, RVAs, GUIDs, paths, decisions.
- Label claims OBSERVED / INFERRED / UNKNOWN; cite evidence (`path:line`, boot tag, dump dir). Never mix boots.
- Corrected facts only; a superseded claim gets at most one line "superseded by X (evidence)".
- **Only what was done.** Document the option carried out: what, why, evidence. Each option not taken gets one line in the same owner doc: `Not chosen: X — reason`; if it was tried, add the evidence (boot tag or path). ADRs follow the same rule.
- Hazards found while trying an option (hang, reset, data risk) stay as warnings, whatever happened to the option.
- Undecided options live in a Knowledge plan, not in `docs/`. Once one is carried out, write it in the owner doc with a line per option not taken, and delete those options from the plan. Parked ideas and user discards: `docs/ROADMAP.md`, under its own rules. `STATUS.md` lists no discarded options.
- One topic doc per subsystem (touch/SPI, PEP/minipep, PMIC/SPMI/buttons, Android facts, dump/forensics, toolchain, safety). New investigation → add a section to the topic doc, not a new file, unless it is a new subsystem.
- Per-boot log: one short entry per image or driver change: hash, variable, result, evidence path. Each boot updates that entry (the first replaces `Boot: pending`); failures get one line too. Keep results of different boots distinguishable. Entries up to G108 keep their old form.
- Dumps are private: cite paths and offsets, never copy dump contents beyond what a finding needs.

## 3. Curation procedure (safe order)
1. **Snapshot first**, for a rewrite, merge or delete. A plain edit of a file already committed in the public or private git needs none; commit first. Knowledge is in neither git: always snapshot it. Otherwise: archive docs (excluding the private archive), `AGENTS.md`, the root entry page, and driver `INSTALL.md` files; `xz -t`; record sha256 in the private archive index. Git tracks only the public allowlist (ADR 0001); private docs/files still need snapshots.
2. **Classify** each doc: KEEP (needed now/next or unique reusable facts) · MERGE (overlaps a topic doc) · ARCHIVE (closed, contributed) · DELETE (never contributed; duplicate/empty). Uncertain → ask the user.
3. **Verify before rewriting.** Check claims against ground truth, in priority: source/ACPI/driver code → per-boot log → `STATUS.md` → file hashes. Findings list: `file:line | WRONG|STALE|CONTRADICTS|DEADREF|DUP | claim | evidence`.
4. **Rewrite/merge** from the verified list: fix WRONG/STALE, resolve CONTRADICTS to the evidenced value, merge DUPs into the owner doc.
5. **Diff check.** For every rewritten/merged doc, extract identifiers (hex `0x…`, hashes, GUIDs, `path:`/file names, boot tags) from snapshot vs new; every identifier dropped must be either intentionally dropped (wrong/superseded) or present in another live doc. Script: `tools/docs_ident_diff.py <old_dir> <new_dir>`.
6. **Archive** originals of ARCHIVE/MERGE items into a private dated tarball (`xz -t`, list count) → only then delete them. Add ≤2-line summaries to the private archive index. Only the main session deletes or moves files, never a subagent.
7. **References.** Run `tools/docs_check.py` (links, cited paths, image hashes; size warnings against §1 do not fail it). Grep live docs for every removed name; repoint to the owner doc. Historical log may keep old names (the archive rule in `AGENTS.md` resolves them).
8. **Indexes + Knowledge.** Regenerate `docs/INDEX.md`; update Knowledge notes that cite moved docs; check for duplicated/conflicting rules (writes, pauses, capture type) across `AGENTS.md`, Knowledge, plan, guides.
9. **Workspace.** Closed scratch → `collect/archive/` (private; verify before any approved removal). Keep PDFs in `docs/refs/`. Preserve original captures and functional packages. Record old/new prefixes in `collect/paths.tsv`; resolve historical citations by substituting the longest matching path prefix. Check active callers separately.

## 4. Archive inventory
Maintainers keep tarball hashes and summaries in the private archive index.
