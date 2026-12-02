# Digest: Dimension 4 — Agent Reliability, Deterministic Arithmetic, Conversational Mutations & Low-Friction UX

**Accessed:** 2026-12-01  
**Scope:** Enforcing code-owned arithmetic & blocking raw file edits, conversational corrections (append-only events vs in-place updates), low-friction intake ("one high-impact question"), meal photo handling without Git bloat, and high-signal clinical daily/weekly digests.

## Claims Extracted

1. **Why LLMs must never perform mental arithmetic (PAL & GSM-Symbolic)**
   - Claim: Even when LLMs correctly decompose multi-step problems, they frequently make arithmetic execution errors in token prediction; offloading computation to a deterministic program runtime (PAL, Gao et al. 2022/2023) systematically eliminates calculation errors, while Apple ML Research's GSM-Symbolic (Mirzadeh et al. 2024) demonstrated that changing numerical values in grade-school math templates exposes fragility in LLM mathematical reasoning.
   - Sources: https://arxiv.org/abs/2211.10435 ; https://arxiv.org/abs/2410.05229
   - Publisher: arXiv (CMU / Apple ML Research)
   - Pub date: 2022-11 (ICML 2023) / 2024-10
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: failure-mode/research

2. **Enforcing CLI-only writes via harness hooks (`PreToolUse`) and catching the Bash loophole**
   - Claim: Claude Code's `PreToolUse` hook mechanism (`code.claude.com/docs/en/hooks`) deterministically blocks forbidden tool calls via JSON `hookSpecificOutput.permissionDecision: "deny"` (with `permissionDecisionReason` fed back to the model) or exit code `2` with `stderr` feedback; however, blocking only `Edit|Write` is insufficient if the agent can write files through `Bash` redirection (`cat`/`sed`), so enforcement must pair `Edit|Write` deny rules with CLI validation/pre-commit checks (and optionally `Bash` path guards).
   - Source: https://code.claude.com/docs/en/hooks
   - Publisher: Anthropic (Claude Code Official Docs)
   - Pub date: 2026 (live official docs)
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: compatibility/security

3. **Append-only event/correction ledger vs. in-place mutation (Event Sourcing + Git JSONL)**
   - Claim: Event Sourcing (Martin Fowler, 2005) captures every state change as an immutable appended event, enabling full audit trails, lossless rollback, and deterministic derived projections. Applied to Git-tracked JSONL food logs, representing corrections ("actually ate half", "150g not 100g", "that was yesterday", "delete the bread") as immutable `amend`/`void` (supersedes/tombstone) events referencing stable short IDs preserves strictly additive (`+`-only) Git diffs and conflict-free `merge=union` merges across devices, whereas in-place JSONL rewrites reintroduce mid-file merge conflicts (the exact tradeoff compared against `Meal-AI-template/scripts/jsonl-edit.py`'s in-place rewrite).
   - Sources: https://martinfowler.com/eaaDev/EventSourcing.html ; https://git-scm.com/docs/gitattributes ; https://github.com/IrinaSer/Meal-AI-template/blob/main/scripts/jsonl-edit.py
   - Publisher: Martin Fowler / Git Project / Meal-AI-template
   - Pub date: 2005-12 / 2026
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: pattern/architecture

4. **Photo-only MLLM nutrition accuracy in diabetes care remains clinically inadequate (SeeFood benchmark, Oct 2026)**
   - Claim: On the SeeFood benchmark (1,680 real-world SNAPMe meal photographs, 275 participant-days, Oct 2026), multimodal LLMs exhibited 52%–90% mean absolute percentage error (MAPE) across nutrients; carbohydrate MAE was 13.3 g (95% CI 12.4–14.3 g), with only 57% of meals within the ±10 g threshold clinically relevant for type 1 diabetes insulin dosing.
   - Source: https://pmc.ncbi.nlm.nih.gov/articles/PMC13738896/
   - Publisher: medRxiv / PubMed Central (PMC13738896)
   - Pub date: 2026-10-24
   - Accessed: 2026-12-01
   - Confidence: high (preprint; directionally corroborated by Nakagawa & Yamamoto *Nutrients* 2026 ~33–47% median error)
   - Class: clinical/accuracy

5. **Why meal photos must stay out of Git history (GitHub large-file limits + real tracker practice)**
   - Claim: Git stores full binary snapshots (poor delta compression on JPEGs/HEICs), causing irreversible repository bloat and hitting hosting size warnings/limits (`docs.github.com`); accordingly, real AI food trackers either explicitly forbid storing meal photos (`meal-tracker-mcp`: "Photos are only for your analysis; never try to store or upload them"; `macro-mcp` stores only optional body-progress photos outside Git) or keep inbox photos outside Git with a 30-day automatic prune TTL (`Meal-AI-template`: `PHOTO_RETENTION_DAYS = 30`).
   - Sources: https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-large-files-on-github ; https://github.com/scwambach/meal-tracker-mcp/blob/main/src/mcp.ts ; https://github.com/IrinaSer/Meal-AI-template/blob/main/CLAUDE.md
   - Publisher: GitHub Docs / `meal-tracker-mcp` / `Meal-AI-template`
   - Pub date: 2026
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: pattern/operational

6. **Synthesized digest & low-friction UX rules from inspected production skills**
   - Claim: Across `macro-mcp`, `macro-coach`, `eats`, `meal-tracker-mcp`, and `Meal-AI-template`, the highest-leverage UX patterns are: (a) return updated day totals & remaining budget automatically on every log command (eliminating extra turns); (b) ask at most one batched clarifying question ONLY for high-impact unknowns (cooking oil/fat, sauce/dressing, drink contents, leftovers/portion when unweighed); (c) keep unlogged days as `null` (never `0`) and exclude them from averages; (d) separate signed bias (`mean_deviation`) from scatter (`mean_abs_deviation`) in weekly digests; (e) render routine daily/weekly summaries deterministically in code without spending LLM tokens; and (f) never moralize or invent clinical targets when none are configured.
   - Sources: https://github.com/frictionlesscode/macro-coach/blob/main/SKILL.md ; https://github.com/frictionlesscode/macro-mcp/blob/main/src/macro_mcp/server.py ; https://github.com/scwambach/meal-tracker-mcp/blob/main/src/mcp.ts ; https://github.com/IrinaSer/Meal-AI-template/blob/main/CLAUDE.md
   - Publisher: Inspected open-source projects
   - Pub date: 2026-07 to 2026-11
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: pattern/ux
